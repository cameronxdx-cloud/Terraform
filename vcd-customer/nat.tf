# Outbound internet: hide each network behind the edge's primary IP. The higher
# priority number means rules in nat_rules win where both match.
resource "vcd_nsxt_nat_rule" "outbound" {
  for_each = { for name, n in var.networks : name => n if n.internet }

  org              = vcd_org.this.name
  edge_gateway_id  = vcd_nsxt_edgegateway.this.id
  name             = "outbound-${each.key}"
  rule_type        = "SNAT"
  external_address = var.public_ips.start
  internal_address = local.network_cidrs[each.key]
  priority         = 1000

  depends_on = [vcd_network_routed_v2.this]
}

resource "vcd_nsxt_app_port_profile" "nat" {
  for_each = { for name, r in var.nat_rules : name => r if r.protocol != null }

  org        = vcd_org.this.name
  context_id = vcd_org_vdc.this.id
  scope      = "TENANT"
  name       = "nat-${each.key}"

  app_port {
    protocol = each.value.protocol
    port     = [each.value.internal_port]
  }
}

resource "vcd_nsxt_nat_rule" "this" {
  for_each = var.nat_rules

  org                      = vcd_org.this.name
  edge_gateway_id          = vcd_nsxt_edgegateway.this.id
  name                     = each.key
  rule_type                = each.value.type
  external_address         = each.value.external_address
  internal_address         = each.value.internal_address
  app_port_profile_id      = each.value.protocol == null ? null : vcd_nsxt_app_port_profile.nat[each.key].id
  dnat_external_port       = each.value.external_port
  snat_destination_address = each.value.destination_address
  priority                 = each.value.priority
  enabled                  = each.value.enabled
  logging                  = each.value.logging

  depends_on = [vcd_network_routed_v2.this]
}
