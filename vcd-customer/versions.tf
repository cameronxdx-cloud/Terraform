terraform {
  required_version = ">= 1.9"

  required_providers {
    vcd = {
      source  = "vmware/vcd"
      version = "~> 3.14"
    }
  }
}

# Logs in as a system administrator, with the customer's org as the default.
# Credentials come from environment variables; see README.md.
provider "vcd" {
  sysorg = "System"
  org    = var.customer
}
