resource "vcd_org" "this" {
  name      = var.customer
  full_name = var.customer_full_name

  # Refuse to destroy an org that still holds anything Terraform didn't create.
  delete_force     = false
  delete_recursive = false

  lifecycle {
    precondition {
      condition     = terraform.workspace == var.customer
      error_message = "Workspace \"${terraform.workspace}\" does not match customer \"${var.customer}\". Run: terraform workspace select -or-create ${var.customer}"
    }
  }
}

resource "vcd_org_user" "admin" {
  count         = var.admin_user == null ? 0 : 1
  org           = vcd_org.this.name
  name          = var.admin_user.name
  full_name     = var.admin_user.full_name
  email_address = var.admin_user.email
  role          = "Organization Administrator"
  password      = var.admin_password
}

resource "vcd_org_vdc" "this" {
  org               = vcd_org.this.name
  name              = "${var.customer}-vdc"
  provider_vdc_name = var.platform.provider_vdc
  network_pool_name = var.platform.network_pool

  allocation_model           = "Flex"
  elasticity                 = var.vdc.elastic
  include_vm_memory_overhead = var.vdc.include_vm_overhead
  allow_over_commit          = var.vdc.allow_over_committed
  cpu_speed                  = var.vdc.vcpu_speed_mhz
  cpu_guaranteed             = var.vdc.cpu_guaranteed
  memory_guaranteed          = var.vdc.memory_guaranteed

  compute_capacity {
    cpu {
      allocated = var.vdc.cpu_mhz
      limit     = var.vdc.cpu_mhz
    }
    memory {
      allocated = var.vdc.memory_gb * 1024
      limit     = var.vdc.memory_gb * 1024
    }
  }

  dynamic "storage_profile" {
    for_each = var.vdc.storage_gb
    content {
      name    = storage_profile.key
      limit   = storage_profile.value * 1024
      default = storage_profile.key == var.vdc.default_storage
    }
  }

  vm_quota                 = var.vdc.vm_quota
  network_quota            = var.vdc.network_quota
  enable_thin_provisioning = var.vdc.thin_provisioning
  enable_fast_provisioning = var.vdc.fast_provisioning
  delete_force             = false
  delete_recursive         = false
}
