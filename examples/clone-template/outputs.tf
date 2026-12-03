output "vm_id" {
  description = "VM ID Proxmox VE picked."
  value       = module.vm.vm_id
}

output "ipv4_address" {
  description = "Address reported by the guest agent."
  value       = module.vm.ipv4_address
}
