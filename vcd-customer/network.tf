data "vcd_external_network_v2" "provider_gateway" {
  name = var.platform.provider_gateway
}

resource "vcd_nsxt_edgegateway" "this" {
  org                 = vcd_org.this.name
  owner_id            = vcd_org_vdc.this.id
  name                = "${var.customer}-edge"
  external_network_id = data.vcd_external_network_v2.provider_gateway.id

  subnet {
    gateway       = var.public_ips.gateway
    prefix_length = var.public_ips.prefix_length
    primary_ip    = var.public_ips.start

    allocated_ips {
      start_address = var.public_ips.start
      end_address   = var.public_ips.end
    }
  }
}

resource "vcd_network_routed_v2" "this" {
  for_each = var.networks

  org             = vcd_org.this.name
  edge_gateway_id = vcd_nsxt_edgegateway.this.id
  name            = each.key
  gateway         = split("/", each.value.gateway)[0]
  prefix_length   = tonumber(split("/", each.value.gateway)[1])
  dns1            = each.value.dns1
  dns2            = each.value.dns2
  dns_suffix      = each.value.dns_suffix

  static_ip_pool {
    start_address = each.value.pool_start
    end_address   = each.value.pool_end
  }
}
