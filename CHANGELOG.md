# Changelog

All notable changes to this module. Versions follow [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-03

First release.

- Proxmox VE VM from a template clone, a cloud image (`import_from` / `file_id`) or an empty disk.
- Cloud-init: generated cloud-config (hostname, FQDN, user, SSH keys, password, packages, timezone, `runcmd`, extra keys), custom user data, or the native user account without snippets; optional vendor-data, meta-data and network-data snippets.
- Multiple NICs with per-NIC static, DHCP or SLAAC addressing (IPv4/IPv6), multiple disks with automatic interface numbering.
- UEFI with EFI disk, TPM, PCI passthrough, serial devices, VGA, startup order, pools, protection.
- Creation-only settings (clone, disks, cloud-init, node, machine, VGA) are ignored after creation.
- `moved` block for VMs created with the homelab-infrastructure module this one grew out of.

[1.0.0]: https://github.com/pascalinthecloud/terraform-proxmox-vm/releases/tag/v1.0.0
