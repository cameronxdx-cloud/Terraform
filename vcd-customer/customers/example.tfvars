# Copy to customers/<customer>.tfvars and replace these example values.
# Only this example file is tracked by git.

customer           = "example"
customer_full_name = "Example Company"

admin_user = {
  name  = "example-admin"
  email = "admin@example.com"
}

platform = {
  provider_vdc         = "PVDC-01"
  network_pool         = "NSXT-Overlay-Pool"
  provider_gateway     = "T0-Provider-Gateway"
  template_org         = "Provider"
  template_catalog     = "Templates"
  service_engine_group = "SEG-Shared"
}

# Only for a shared service engine group. Remove for a dedicated one.
alb = {
  max_virtual_services      = 10
  reserved_virtual_services = 2
}

vdc = {
  cpu_mhz         = 20000
  memory_gb       = 64
  storage_gb      = { "Gold" = 1000 }
  default_storage = "Gold"
}

public_ips = {
  gateway       = "203.0.113.1"
  prefix_length = 24
  start         = "203.0.113.10" # edge primary IP, used for outbound SNAT
  end           = "203.0.113.13"
}

networks = {
  web = {
    gateway    = "10.10.10.1/24"
    pool_start = "10.10.10.10"
    pool_end   = "10.10.10.200"
    dns1       = "10.10.20.10"
  }
  app = {
    gateway    = "10.10.20.1/24"
    pool_start = "10.10.20.10"
    pool_end   = "10.10.20.200"
    dns1       = "10.10.20.10"
  }
}

nat_rules = {
  # SSH from outside on 203.0.113.11:2222 to app-01 port 22
  ssh-app-01 = {
    type             = "DNAT"
    external_address = "203.0.113.11"
    external_port    = "2222"
    internal_address = "10.10.20.11"
    protocol         = "TCP"
    internal_port    = "22"
  }

  # Don't translate traffic to the customer's office
  no-nat-office = {
    type                = "NO_SNAT"
    internal_address    = "10.10.0.0/16"
    destination_address = "192.168.50.0/24"
  }
}

firewall_rules = [
  {
    name         = "ssh-from-office"
    direction    = "IN"
    sources      = ["198.51.100.20"]
    destinations = ["10.10.20.11"] # internal address and port, after DNAT
    protocol     = "TCP"
    ports        = ["22"]
  },
]

load_balancers = {
  web = {
    vip     = "203.0.113.12"
    port    = 80
    members = ["web-01", "web-02"]
  }

  # Import the certificate into the customer's org first; see README.md.
  # web-https = {
  #   vip         = "203.0.113.12"
  #   port        = 443
  #   type        = "HTTPS"
  #   certificate = "example-cert"
  #   members     = ["web-01", "web-02"]
  # }
}

vms = {
  web-01 = { template = "Ubuntu-24.04", network = "web", ip = "10.10.10.11" }
  web-02 = { template = "Ubuntu-24.04", network = "web", ip = "10.10.10.12" }

  app-01 = {
    template      = "Ubuntu-24.04"
    network       = "app"
    ip            = "10.10.20.11"
    cpus          = 4
    memory_gb     = 16
    data_disks_gb = [100]
  }
}
