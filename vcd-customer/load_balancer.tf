locals {
  alb_count = length(var.load_balancers) > 0 ? 1 : 0
}

data "vcd_nsxt_alb_service_engine_group" "this" {
  count = local.alb_count
  name  = var.platform.service_engine_group
}

data "vcd_library_certificate" "this" {
  for_each = toset([for lb in values(var.load_balancers) : lb.certificate if lb.certificate != null])

  org   = vcd_org.this.name
  alias = each.key
}

resource "vcd_nsxt_alb_settings" "this" {
  count = local.alb_count

  org                   = vcd_org.this.name
  edge_gateway_id       = vcd_nsxt_edgegateway.this.id
  is_active             = true
  supported_feature_set = var.alb.feature_set
}

resource "vcd_nsxt_alb_edgegateway_service_engine_group" "this" {
  count = local.alb_count

  org                       = vcd_org.this.name
  edge_gateway_id           = vcd_nsxt_alb_settings.this[0].edge_gateway_id
  service_engine_group_id   = data.vcd_nsxt_alb_service_engine_group.this[0].id
  max_virtual_services      = var.alb.max_virtual_services
  reserved_virtual_services = var.alb.reserved_virtual_services
}

resource "vcd_nsxt_alb_pool" "this" {
  for_each = var.load_balancers

  org             = vcd_org.this.name
  edge_gateway_id = vcd_nsxt_alb_settings.this[0].edge_gateway_id
  name            = "${each.key}-pool"
  algorithm       = each.value.algorithm
  default_port    = each.value.member_port

  dynamic "member" {
    for_each = each.value.members
    content {
      ip_address = var.vms[member.value].ip
      port       = each.value.member_port
    }
  }

  health_monitor {
    type = each.value.health_monitor
  }

  dynamic "persistence_profile" {
    for_each = each.value.sticky_sessions ? [1] : []
    content {
      type = "CLIENT_IP"
    }
  }
}

resource "vcd_nsxt_alb_virtual_service" "this" {
  for_each = var.load_balancers

  org                      = vcd_org.this.name
  edge_gateway_id          = vcd_nsxt_alb_settings.this[0].edge_gateway_id
  name                     = each.key
  pool_id                  = vcd_nsxt_alb_pool.this[each.key].id
  service_engine_group_id  = vcd_nsxt_alb_edgegateway_service_engine_group.this[0].service_engine_group_id
  virtual_ip_address       = each.value.vip
  application_profile_type = each.value.type
  ca_certificate_id        = each.value.certificate == null ? null : data.vcd_library_certificate.this[each.value.certificate].id

  service_port {
    start_port  = each.value.port
    type        = "TCP_PROXY"
    ssl_enabled = each.value.certificate != null
  }
}
