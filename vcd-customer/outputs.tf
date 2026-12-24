output "org" {
  value = vcd_org.this.name
}

output "edge_primary_ip" {
  value = var.public_ips.start
}

output "load_balancers" {
  description = "Load balancer addresses."
  value       = { for name, lb in var.load_balancers : name => "${lb.vip}:${lb.port}" }
}

output "vm_ips" {
  value = { for name, vm in vcd_vapp_vm.this : name => vm.network[0].ip }
}
