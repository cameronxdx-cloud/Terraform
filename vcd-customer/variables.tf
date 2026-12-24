# ---------- Customer ----------

variable "customer" {
  description = "Short customer name. Used as the org name, as a prefix for other objects, and as the workspace name."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.customer))
    error_message = "customer must be 2-31 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "customer_full_name" {
  description = "Customer's full name, shown in VCD."
  type        = string
}

variable "admin_user" {
  description = "Organization administrator to create for the customer. The password comes from admin_password. Null creates none."
  type = object({
    name      = string
    full_name = optional(string)
    email     = optional(string)
  })
  default = null
}

variable "admin_password" {
  description = "Password for admin_user. Set it with TF_VAR_admin_password, not in a file."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.admin_user == null || var.admin_password != null
    error_message = "admin_password is required when admin_user is set."
  }
}

# ---------- Provider resources that already exist in VCD ----------

variable "platform" {
  description = "Names of existing provider-level objects in VCD."
  type = object({
    provider_vdc         = string
    network_pool         = string
    provider_gateway     = string # Tier-0 or VRF, shown in VCD as a provider gateway
    template_org         = string # org that owns the template catalog
    template_catalog     = string # must be shared with the customer's org
    service_engine_group = optional(string)
  })
}

# ---------- Resources ----------

variable "vdc" {
  description = "Size of the customer's virtual data center (Flex allocation model)."
  type = object({
    cpu_mhz              = number
    memory_gb            = number
    vcpu_speed_mhz       = optional(number, 1000)
    cpu_guaranteed       = optional(number, 0.2)
    memory_guaranteed    = optional(number, 0.5)
    vm_quota             = optional(number, 0) # 0 = unlimited
    network_quota        = optional(number, 10)
    storage_gb           = map(number) # storage policy name => limit
    default_storage      = string
    thin_provisioning    = optional(bool, true)
    fast_provisioning    = optional(bool, false)
    include_vm_overhead  = optional(bool, true)
    elastic              = optional(bool, false)
    allow_over_committed = optional(bool, false)
  })

  validation {
    condition     = contains(keys(var.vdc.storage_gb), var.vdc.default_storage)
    error_message = "vdc.default_storage must be one of the policies in vdc.storage_gb."
  }

  validation {
    condition     = alltrue([for gb in values(var.vdc.storage_gb) : gb > 0])
    error_message = "Every storage limit must be above 0; VCD treats 0 as unlimited."
  }

  validation {
    condition     = var.vdc.network_quota >= length(var.networks)
    error_message = "vdc.network_quota is lower than the number of networks."
  }
}

# ---------- Edge and networks ----------

variable "public_ips" {
  description = "Public IP range allocated to the customer's edge gateway. The first address is the edge's primary IP."
  type = object({
    gateway       = string # must match the provider gateway's subnet
    prefix_length = number
    start         = string
    end           = string
  })

  validation {
    condition     = alltrue([for ip in [var.public_ips.gateway, var.public_ips.start, var.public_ips.end] : can(cidrhost("${ip}/32", 0))])
    error_message = "public_ips gateway, start and end must be IPv4 addresses."
  }
}

variable "networks" {
  description = "Routed networks, as name => settings. gateway is the edge's address with prefix, such as 10.10.10.1/24."
  type = map(object({
    gateway    = string
    pool_start = string
    pool_end   = string
    dns1       = optional(string)
    dns2       = optional(string)
    dns_suffix = optional(string)
    internet   = optional(bool, true) # outbound SNAT and firewall access
  }))

  validation {
    condition     = alltrue([for n in values(var.networks) : can(cidrnetmask(n.gateway))])
    error_message = "Every network gateway must be an IPv4 address with prefix, such as 10.10.10.1/24."
  }
}

# ---------- NAT ----------

variable "nat_rules" {
  description = "Extra NAT rules, as name => settings. Outbound SNAT for networks with internet = true is added automatically."
  type = map(object({
    type                = string
    external_address    = optional(string)
    internal_address    = optional(string)
    protocol            = optional(string) # TCP or UDP; null = any
    external_port       = optional(string) # DNAT and NO_DNAT only
    internal_port       = optional(string)
    destination_address = optional(string) # SNAT and NO_SNAT only
    priority            = optional(number, 0)
    enabled             = optional(bool, true)
    logging             = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.nat_rules) : contains(["DNAT", "NO_DNAT", "SNAT", "NO_SNAT", "REFLEXIVE"], r.type)])
    error_message = "NAT rule type must be DNAT, NO_DNAT, SNAT, NO_SNAT or REFLEXIVE."
  }

  validation {
    condition = alltrue([for r in values(var.nat_rules) :
      (r.type == "NO_SNAT" || r.external_address != null) && (r.type == "NO_DNAT" || r.internal_address != null)
    ])
    error_message = "NAT rules need external_address (except NO_SNAT) and internal_address (except NO_DNAT)."
  }

  validation {
    condition     = alltrue([for r in values(var.nat_rules) : (r.protocol == null) == (r.internal_port == null)])
    error_message = "Set protocol and internal_port together, or leave both out."
  }

  validation {
    condition     = alltrue([for r in values(var.nat_rules) : r.type != "DNAT" || r.external_port == null || r.internal_port != null])
    error_message = "A DNAT rule with external_port also needs protocol and internal_port."
  }
}

# ---------- Firewall ----------

variable "firewall_rules" {
  description = <<-EOT
    Edge firewall rules, applied in this order. sources and destinations take
    network names, IPs, CIDRs or IP ranges; empty means any. The edge checks
    the internal address and port for DNAT traffic. Rules for load balancers
    and outbound internet are added after these.
  EOT
  type = list(object({
    name         = string
    action       = optional(string, "ALLOW")
    direction    = optional(string, "IN_OUT")
    sources      = optional(set(string), [])
    destinations = optional(set(string), [])
    protocol     = optional(string) # TCP, UDP or ICMPv4; null = any
    ports        = optional(set(string), [])
    enabled      = optional(bool, true)
    logging      = optional(bool, false)
  }))
  default = []

  validation {
    condition     = length(distinct(var.firewall_rules[*].name)) == length(var.firewall_rules)
    error_message = "Firewall rule names must be unique."
  }

  validation {
    condition = alltrue([for r in var.firewall_rules :
      contains(["ALLOW", "DROP", "REJECT"], r.action) && contains(["IN", "OUT", "IN_OUT"], r.direction)
    ])
    error_message = "Firewall action must be ALLOW, DROP or REJECT, and direction must be IN, OUT or IN_OUT."
  }

  validation {
    condition = alltrue([for r in var.firewall_rules :
      r.protocol == null ? length(r.ports) == 0 : (
        r.protocol == "ICMPv4" ? length(r.ports) == 0 : contains(["TCP", "UDP"], r.protocol) && length(r.ports) > 0
      )
    ])
    error_message = "Firewall protocol must be TCP or UDP with ports, or ICMPv4 or null without ports."
  }

  validation {
    condition = alltrue(flatten([for r in var.firewall_rules : [
      for a in setunion(r.sources, r.destinations) : contains(keys(var.networks), a) || can(regex("^[0-9.]+(/[0-9]+|-[0-9.]+)?$", a))
    ]]))
    error_message = "Firewall sources and destinations must be a name from networks, or an IPv4 address, CIDR or range."
  }
}

# ---------- Load balancers ----------

variable "load_balancers" {
  description = "Avi (NSX ALB) load balancers, as name => settings. members are names from vms."
  type = map(object({
    vip             = string
    port            = number
    type            = optional(string, "HTTP")
    certificate     = optional(string) # name in the org's certificate library
    members         = set(string)
    member_port     = optional(number, 80)
    algorithm       = optional(string, "LEAST_CONNECTIONS")
    health_monitor  = optional(string, "TCP")
    sticky_sessions = optional(bool, false)
    allowed_sources = optional(set(string), []) # empty = any
  }))
  default = {}

  validation {
    condition     = alltrue([for lb in values(var.load_balancers) : contains(["HTTP", "HTTPS", "L4", "L4_TLS"], lb.type)])
    error_message = "Load balancer type must be HTTP, HTTPS, L4 or L4_TLS."
  }

  validation {
    condition     = alltrue([for lb in values(var.load_balancers) : contains(["HTTPS", "L4_TLS"], lb.type) == (lb.certificate != null)])
    error_message = "HTTPS and L4_TLS load balancers need a certificate; the other types can't use one."
  }

  validation {
    condition     = length(var.load_balancers) == 0 || var.platform.service_engine_group != null
    error_message = "platform.service_engine_group is required when load_balancers is set."
  }

  validation {
    condition = alltrue(flatten([for lb in values(var.load_balancers) : [
      for m in lb.members : try(var.vms[m].ip, null) != null
    ]]))
    error_message = "Every load balancer member must be a VM from vms with a fixed ip."
  }
}

variable "alb" {
  description = "Load balancer capacity on the customer's edge. Set the two limits only for a shared service engine group."
  type = object({
    feature_set               = optional(string) # STANDARD or PREMIUM
    max_virtual_services      = optional(number)
    reserved_virtual_services = optional(number)
  })
  default = {}
}

# ---------- VMs ----------

variable "vms" {
  description = "VMs, as name => settings. The name is also the hostname. Leave ip out to take one from the network's pool."
  type = map(object({
    template        = string
    network         = string
    ip              = optional(string) # must be inside the network's pool
    cpus            = optional(number, 2)
    memory_gb       = optional(number, 4)
    os_disk_gb      = optional(number) # grow the template's first disk
    data_disks_gb   = optional(list(number), [])
    storage_policy  = optional(string)
    init_script     = optional(string)
    power_on        = optional(bool, true)
    vapp            = optional(string, "servers")
    disk_controller = optional(string, "paravirtual") # must match the template
  }))
  default = {}

  validation {
    condition     = alltrue([for name in keys(var.vms) : can(regex("^[A-Za-z0-9][A-Za-z0-9-]{0,14}$", name))])
    error_message = "VM names must be 1-15 letters, digits or hyphens, so they also work as Windows hostnames."
  }

  validation {
    condition     = alltrue([for vm in values(var.vms) : contains(keys(var.networks), vm.network)])
    error_message = "Every VM's network must be a name from networks."
  }

  validation {
    condition     = alltrue([for vm in values(var.vms) : vm.storage_policy == null || contains(keys(var.vdc.storage_gb), coalesce(vm.storage_policy, "-"))])
    error_message = "Every VM's storage_policy must be one of the policies in vdc.storage_gb."
  }

  validation {
    condition     = alltrue([for vm in values(var.vms) : length(vm.data_disks_gb) <= 15])
    error_message = "A VM can have at most 15 data disks."
  }
}
