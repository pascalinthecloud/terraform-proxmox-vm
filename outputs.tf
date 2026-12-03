output "id" {
  description = "Terraform ID of the VM resource."
  value       = proxmox_virtual_environment_vm.this.id
}

output "vm_id" {
  description = "VM ID (the one Proxmox VE picked, if vm_id was null)."
  value       = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  description = "Name of the VM."
  value       = proxmox_virtual_environment_vm.this.name
}

output "node_name" {
  description = "Node the VM was created on (later migrations are not tracked)."
  value       = proxmox_virtual_environment_vm.this.node_name
}

output "mac_addresses" {
  description = "MAC addresses, from the guest agent or else the network device configuration."
  value       = proxmox_virtual_environment_vm.this.mac_addresses
}

output "network_interface_names" {
  description = "Interface names reported by the guest agent (empty without the agent)."
  value       = proxmox_virtual_environment_vm.this.network_interface_names
}

output "ipv4_addresses" {
  description = "IPv4 addresses per interface reported by the guest agent, in the order of network_interface_names (empty without the agent)."
  value       = proxmox_virtual_environment_vm.this.ipv4_addresses
}

output "ipv6_addresses" {
  description = "IPv6 addresses per interface reported by the guest agent, in the order of network_interface_names (empty without the agent)."
  value       = proxmox_virtual_environment_vm.this.ipv6_addresses
}

output "ipv4_address" {
  description = "First IPv4 address that is not loopback or link-local: the configured static address, else the one the guest agent reports. Null if none is known yet."
  value = try(coalesce(
    try(split("/", [for n in var.network_devices : n.ipv4_address if n.ipv4_address != null && n.ipv4_address != "dhcp"][0])[0], null),
    try([for ip in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) : ip if !startswith(ip, "127.") && !startswith(ip, "169.254.")][0], null),
  ), null)
}

output "user_data" {
  description = "The cloud-config handed to the VM as user-data snippet (null without snippets). Sensitive, as it may hold a password."
  value       = local.snippets_enabled ? local.user_data : null
  sensitive   = true
}

output "user_data_file_id" {
  description = "ID of the user-data snippet (e.g. local:snippets/vm-100-user-data.yaml), or null without snippets."
  value       = one(proxmox_virtual_environment_file.user_data[*].id)
}
