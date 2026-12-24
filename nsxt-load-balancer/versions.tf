terraform {
  required_version = ">= 1.5"

  required_providers {
    nsxt = {
      source  = "vmware/nsxt"
      version = "~> 3.12"
    }
  }
}

# Host and credentials come from NSXT_MANAGER_HOST, NSXT_USERNAME and
# NSXT_PASSWORD, so they never end up in a file.
provider "nsxt" {}
