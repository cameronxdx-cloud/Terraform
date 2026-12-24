locals {
  # 10.10.10.1/24 => 10.10.10.0/24
  network_cidrs = { for name, n in var.networks : name => cidrsubnet(n.gateway, 0, 0) }

  internet_networks = toset([for name, n in var.networks : name if n.internet])

  # Customer rules first, then load balancer VIPs, then outbound internet.
  # Traffic that matches no rule falls to the edge's default rule.
  firewall_rules = concat(
    [for r in var.firewall_rules : merge(r, { key = r.name })],
    [for name, lb in var.load_balancers : {
      key          = "lb-${name}"
      name         = "lb-${name}"
      action       = "ALLOW"
      direction    = "IN"
      sources      = lb.allowed_sources
      destinations = toset([lb.vip])
      protocol     = "TCP"
      ports        = toset([tostring(lb.port)])
      enabled      = true
      logging      = false
    }],
    length(local.internet_networks) == 0 ? [] : [{
      key          = "outbound-internet"
      name         = "outbound-internet"
      action       = "ALLOW"
      direction    = "OUT"
      sources      = local.internet_networks
      destinations = toset([])
      protocol     = null
      ports        = toset([])
      enabled      = true
      logging      = false
    }],
  )

  # One IP set per non-empty side of each rule.
  ip_sets = merge(
    { for r in local.firewall_rules : "${r.key}-src" => r.sources if length(r.sources) > 0 },
    { for r in local.firewall_rules : "${r.key}-dst" => r.destinations if length(r.destinations) > 0 },
  )
}

resource "vcd_nsxt_ip_set" "this" {
  for_each = local.ip_sets

  org             = vcd_org.this.name
  edge_gateway_id = vcd_nsxt_edgegateway.this.id
  name            = "fw-${each.key}"
  ip_addresses    = [for a in each.value : lookup(local.network_cidrs, a, a)]
}

resource "vcd_nsxt_app_port_profile" "firewall" {
  for_each = { for r in local.firewall_rules : r.key => r if r.protocol != null }

  org        = vcd_org.this.name
  context_id = vcd_org_vdc.this.id
  scope      = "TENANT"
  name       = "fw-${each.key}"

  app_port {
    protocol = each.value.protocol
    port     = each.value.ports
  }
}

resource "vcd_nsxt_firewall" "this" {
  count = length(local.firewall_rules) > 0 ? 1 : 0

  org             = vcd_org.this.name
  edge_gateway_id = vcd_nsxt_edgegateway.this.id

  dynamic "rule" {
    for_each = local.firewall_rules
    content {
      name                 = rule.value.name
      action               = rule.value.action
      direction            = rule.value.direction
      ip_protocol          = "IPV4"
      source_ids           = length(rule.value.sources) > 0 ? [vcd_nsxt_ip_set.this["${rule.value.key}-src"].id] : []
      destination_ids      = length(rule.value.destinations) > 0 ? [vcd_nsxt_ip_set.this["${rule.value.key}-dst"].id] : []
      app_port_profile_ids = rule.value.protocol != null ? [vcd_nsxt_app_port_profile.firewall[rule.value.key].id] : []
      enabled              = rule.value.enabled
      logging              = rule.value.logging
    }
  }
}
