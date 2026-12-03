variable "proxmox_endpoint" {
  description = "Proxmox VE API URL, e.g. https://pve.example.com:8006/."
  type        = string
}

variable "proxmox_api_token" {
  description = "Proxmox VE API token, user@realm!tokenid=secret."
  type        = string
  sensitive   = true
}
