locals {
  https = var.certificate_name != null

  persistence_path = var.sticky_sessions ? nsxt_policy_lb_cookie_persistence_profile.this[0].path : null
}

data "nsxt_policy_tier1_gateway" "this" {
  display_name = var.tier1_gateway_name
}

data "nsxt_policy_certificate" "this" {
  count        = local.https ? 1 : 0
  display_name = var.certificate_name
}

resource "nsxt_policy_lb_service" "this" {
  display_name      = "${var.name}-lb"
  connectivity_path = data.nsxt_policy_tier1_gateway.this.path
  size              = var.lb_size

  lifecycle {
    precondition {
      condition     = data.nsxt_policy_tier1_gateway.this.edge_cluster_path != ""
      error_message = "Tier-1 gateway ${var.tier1_gateway_name} has no Edge cluster, so it cannot run a load balancer."
    }
  }
}

resource "nsxt_policy_lb_http_monitor_profile" "this" {
  display_name          = "${var.name}-http-monitor"
  monitor_port          = var.server_port
  request_method        = "GET"
  request_url           = var.health_check_path
  request_version       = "HTTP_VERSION_1_1"
  response_status_codes = [200]
  interval              = 5
  timeout               = 5
  fall_count            = 3
  rise_count            = 3
}

resource "nsxt_policy_lb_pool" "this" {
  display_name         = "${var.name}-pool"
  algorithm            = var.algorithm
  active_monitor_paths = [nsxt_policy_lb_http_monitor_profile.this.path]

  dynamic "member" {
    for_each = var.servers
    content {
      display_name = member.key
      ip_address   = member.value
      port         = tostring(var.server_port)
    }
  }

  # Return traffic always comes back through the load balancer.
  snat {
    type = "AUTOMAP"
  }
}

# Servers see the load balancer's IP because of SNAT; the client IP is in
# X-Forwarded-For.
resource "nsxt_policy_lb_http_application_profile" "app" {
  display_name    = "${var.name}-app-profile"
  x_forwarded_for = "INSERT"
}

resource "nsxt_policy_lb_http_application_profile" "redirect" {
  count                  = local.https ? 1 : 0
  display_name           = "${var.name}-redirect-profile"
  http_redirect_to_https = true
}

resource "nsxt_policy_lb_cookie_persistence_profile" "this" {
  count        = var.sticky_sessions ? 1 : 0
  display_name = "${var.name}-cookie"
  cookie_name  = "NSXLB"
  cookie_mode  = "INSERT"
}

# Port 80: serves the pool, or redirects when HTTPS is enabled.
resource "nsxt_policy_lb_virtual_server" "http" {
  display_name             = "${var.name}-http"
  service_path             = nsxt_policy_lb_service.this.path
  application_profile_path = local.https ? nsxt_policy_lb_http_application_profile.redirect[0].path : nsxt_policy_lb_http_application_profile.app.path
  ip_address               = var.vip
  ports                    = ["80"]
  pool_path                = local.https ? null : nsxt_policy_lb_pool.this.path
  persistence_profile_path = local.https ? null : local.persistence_path
}

# Port 443: TLS ends here and traffic to the pool is plain HTTP.
resource "nsxt_policy_lb_virtual_server" "https" {
  count                    = local.https ? 1 : 0
  display_name             = "${var.name}-https"
  service_path             = nsxt_policy_lb_service.this.path
  application_profile_path = nsxt_policy_lb_http_application_profile.app.path
  ip_address               = var.vip
  ports                    = ["443"]
  pool_path                = nsxt_policy_lb_pool.this.path
  persistence_profile_path = local.persistence_path

  client_ssl {
    default_certificate_path = data.nsxt_policy_certificate.this[0].path
  }
}
