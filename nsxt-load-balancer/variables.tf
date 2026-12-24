variable "name" {
  description = "Prefix for the names of all objects created."
  type        = string
  default     = "web"
}

variable "tier1_gateway_name" {
  description = "Display name of the existing Tier-1 gateway. It must have an Edge cluster and no other load balancer."
  type        = string
}

variable "lb_size" {
  description = "Load balancer size. The Edge nodes must have capacity for it."
  type        = string
  default     = "SMALL"

  validation {
    condition     = contains(["SMALL", "MEDIUM", "LARGE", "XLARGE"], var.lb_size)
    error_message = "lb_size must be SMALL, MEDIUM, LARGE or XLARGE."
  }
}

variable "vip" {
  description = "Virtual IP address that clients connect to."
  type        = string

  validation {
    condition     = can(cidrhost("${var.vip}/32", 0))
    error_message = "vip must be an IPv4 address."
  }
}

variable "servers" {
  description = "Backend servers, as name => IPv4 address."
  type        = map(string)

  validation {
    condition     = length(var.servers) > 0 && alltrue([for ip in values(var.servers) : can(cidrhost("${ip}/32", 0))])
    error_message = "servers needs at least one entry, and every value must be an IPv4 address."
  }
}

variable "server_port" {
  description = "Port the backend servers listen on (HTTP)."
  type        = number
  default     = 80
}

variable "algorithm" {
  description = "Load balancing algorithm."
  type        = string
  default     = "ROUND_ROBIN"

  validation {
    condition     = contains(["ROUND_ROBIN", "LEAST_CONNECTION", "IP_HASH"], var.algorithm)
    error_message = "algorithm must be ROUND_ROBIN, LEAST_CONNECTION or IP_HASH."
  }
}

variable "health_check_path" {
  description = "URL path the health monitor requests. It must return 200."
  type        = string
  default     = "/"
}

variable "sticky_sessions" {
  description = "Keep each client on the same server, using a cookie."
  type        = bool
  default     = false
}

variable "certificate_name" {
  description = "Display name of a certificate already imported into NSX. If set, HTTPS is served on 443 and HTTP redirects to it."
  type        = string
  default     = null
}
