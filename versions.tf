terraform {
  # 1.5: optional() object attributes with defaults, moved blocks, check blocks.
  # Works with Terraform and OpenTofu alike.
  required_version = ">= 1.5.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.98.0"
    }
  }
}
