locals {
  vapp_networks = { for pair in distinct([for vm in values(var.vms) : { vapp = vm.vapp, network = vm.network }]) :
    "${pair.vapp}/${pair.network}" => pair
  }

  data_disks = merge([for name, vm in var.vms : {
    for i, gb in vm.data_disks_gb : "${name}/${i + 1}" => { vm = name, number = i + 1, gb = gb }
  }]...)
}

data "vcd_catalog" "templates" {
  count = length(var.vms) > 0 ? 1 : 0
  org   = var.platform.template_org
  name  = var.platform.template_catalog
}

data "vcd_catalog_vapp_template" "this" {
  for_each = toset([for vm in values(var.vms) : vm.template])

  org        = var.platform.template_org
  catalog_id = data.vcd_catalog.templates[0].id
  name       = each.key
}

resource "vcd_vapp" "this" {
  for_each = toset([for vm in values(var.vms) : vm.vapp])

  org  = vcd_org.this.name
  vdc  = vcd_org_vdc.this.name
  name = "${var.customer}-${each.key}"
}

resource "vcd_vapp_org_network" "this" {
  for_each = local.vapp_networks

  org              = vcd_org.this.name
  vdc              = vcd_org_vdc.this.name
  vapp_name        = vcd_vapp.this[each.value.vapp].name
  org_network_name = vcd_network_routed_v2.this[each.value.network].name
}

resource "vcd_vapp_vm" "this" {
  for_each = var.vms

  org              = vcd_org.this.name
  vdc              = vcd_org_vdc.this.name
  vapp_name        = vcd_vapp.this[each.value.vapp].name
  name             = each.key
  computer_name    = each.key
  vapp_template_id = data.vcd_catalog_vapp_template.this[each.value.template].id
  cpus             = each.value.cpus
  memory           = each.value.memory_gb * 1024
  storage_profile  = coalesce(each.value.storage_policy, var.vdc.default_storage)
  power_on         = each.value.power_on

  # Fail instead of powering off a running VM to apply a change.
  prevent_update_power_off = true

  network {
    type               = "org"
    name               = vcd_vapp_org_network.this["${each.value.vapp}/${each.value.network}"].org_network_name
    ip_allocation_mode = each.value.ip == null ? "POOL" : "MANUAL"
    ip                 = each.value.ip
    is_primary         = true
  }

  dynamic "override_template_disk" {
    for_each = each.value.os_disk_gb == null ? [] : [each.value.os_disk_gb]
    content {
      bus_type    = each.value.disk_controller
      bus_number  = 0
      unit_number = 0
      size_in_mb  = override_template_disk.value * 1024
    }
  }

  # VCD generates a different administrator/root password for each VM.
  customization {
    enabled                    = true
    allow_local_admin_password = true
    auto_generate_password     = true
    initscript                 = each.value.init_script
  }
}

resource "vcd_vm_internal_disk" "data" {
  for_each = local.data_disks

  org        = vcd_org.this.name
  vdc        = vcd_org_vdc.this.name
  vapp_name  = vcd_vapp_vm.this[each.value.vm].vapp_name
  vm_name    = vcd_vapp_vm.this[each.value.vm].name
  bus_type   = "paravirtual"
  bus_number = 1
  # SCSI unit 7 is reserved for the controller.
  unit_number = each.value.number <= 7 ? each.value.number - 1 : each.value.number
  size_in_mb  = each.value.gb * 1024
}
