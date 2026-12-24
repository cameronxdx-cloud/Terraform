output "url" {
  description = "Address to test from a client."
  value       = "${local.https ? "https" : "http"}://${var.vip}/"
}
