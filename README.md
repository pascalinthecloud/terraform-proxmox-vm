# terraform-proxmox-vm

Terraform / OpenTofu module for **Proxmox VE virtual machines with cloud-init**, built on the [bpg/proxmox](https://registry.terraform.io/providers/bpg/proxmox/latest) provider.

- **Clone a template** or **build from a cloud image** (`import_from` / `file_id`) or an empty disk
- **Cloud-init three ways**: a generated cloud-config (hostname, user, SSH keys, packages, timezone, `runcmd`, plus any extra keys), your **own cloud-config**, or Proxmox VE's **native user account** without snippets
- Optional **vendor-data, meta-data and network-data** snippets
- **Multiple NICs**, each with VLAN, MTU, firewall, MAC and its own static, DHCP or SLAAC address (IPv4 and IPv6)
- **Multiple disks** with interfaces numbered for you (`virtio1`, `virtio2`, ... after `virtio0`)
- **UEFI** (EFI disk, Secure Boot keys), **TPM**, **PCI passthrough**, serial console, startup order, pools, protection
- Defaults that suit most Linux guests: x86-64-v2-AES CPU, guest agent on and installed, discard + iothread on disks
- **Plans stay quiet** after creation: settings that only matter on first boot are ignored (see [Creation-only settings](#creation-only-settings))

## Usage

```hcl
module "app01" {
  source = "github.com/pascalinthecloud/terraform-proxmox-vm?ref=v1.0.0"

  name      = "app01"
  node_name = "pve01"
  clone     = { vm_id = 9000 } # a cloud-init ready template

  cpu    = { cores = 2 }
  memory = { dedicated = 4096 }

  os_disk = { size = 32 }

  network_devices = [{
    vlan_id      = 20
    ipv4_address = "192.0.2.10/24"
    ipv4_gateway = "192.0.2.1"
  }]

  cloud_init = {
    dns                 = { domain = "example.com", servers = ["192.0.2.1"] }
    username            = "admin"
    ssh_authorized_keys = [file("~/.ssh/id_ed25519.pub")]
  }
}
```

More in [`examples/`](examples):

| Example | Shows |
|---------|-------|
| [clone-template](examples/clone-template) | Clone a template, DHCP, generated cloud-config with a user and SSH key |
| [cloud-image](examples/cloud-image) | No template: download the Ubuntu cloud image and import it, UEFI, serial console, static IP, data disk, extra cloud-config keys |
| [custom-cloud-init](examples/custom-cloud-init) | Your own cloud-config (grow an LVM root), two NICs (static IPv4 + SLAAC), template on another node, startup order |

## Requirements

- **Provider:** bpg/proxmox `>= 0.98.0`, Terraform or OpenTofu `>= 1.5`.
- **Snippets** (the default): the provider uploads cloud-init snippets **over SSH**, so configure its [`ssh` block](https://registry.terraform.io/providers/bpg/proxmox/latest/docs#ssh-connection). The datastore in `cloud_init.snippets_datastore_id` (default `local`) needs the **Snippets** content type (Datacenter → Storage → Edit → Content). Without SSH access, set `cloud_init.use_snippets = false`.
- **Template or image** with cloud-init. The generated cloud-config installs `qemu-guest-agent`, so the image needs a package manager and network access on first boot (or bake the agent into the template).
- **Cloud images** via `os_disk.import_from` need a datastore with the **Import** content type (recent Proxmox VE releases); `os_disk.file_id` works with an `iso` datastore.

## Cloud-init

The module attaches a cloud-init drive (`cloud_init.enabled`, default `true`) with the DNS settings from `cloud_init.dns` and one IP configuration per entry of `network_devices`. User data comes from one of three sources:

| | Set | User data |
|-|-----|-----------|
| 1 | `cloud_init.user_data` | Your cloud-config, uploaded as-is. Must start with a header such as `#cloud-config`. |
| 2 | *(default)* | A generated cloud-config, see below. `cloud_init_extra_config` merges further top-level keys into it. |
| 3 | `cloud_init.use_snippets = false` | No snippet: Proxmox VE's own user account settings (`username`, `ssh_authorized_keys`, `cloud_init_password`). |

The generated cloud-config (2):

```yaml
#cloud-config
hostname: <name>
fqdn: <name>.<cloud_init.dns.domain>       # with a domain
manage_etc_hosts: true
package_update: true
package_upgrade: true                     # cloud_init.package_upgrade
package_reboot_if_required: true          # cloud_init.package_upgrade
packages: [qemu-guest-agent]              # cloud_init.packages
timezone: Europe/Berlin                   # cloud_init.timezone
users:                                    # with cloud_init.username
  - name: <username>
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    lock_passwd: true                     # false with cloud_init_password
    ssh_authorized_keys: [...]
ssh_authorized_keys: [...]                # without username: the image's default user
runcmd:
  - systemctl enable --now qemu-guest-agent
  - ...                                   # cloud_init.runcmd
# + cloud_init_extra_config (write_files, mounts, apt, ...)
```

The `user_data` output shows what a VM got.

Add `vendor_data`, `meta_data` or `network_data` to `cloud_init` to upload these as snippets too. `network_data` replaces the per-NIC IP configuration.

## Creation-only settings

Some settings only matter when the VM is created, and the module ignores later changes to them (`lifecycle.ignore_changes`):

| Ignored | Why |
|---------|-----|
| `clone` | A new template ID (e.g. after rebuilding the template) must not rebuild every VM cloned from the old one. |
| `os_disk`, `data_disks` | Disks are resized and moved in Proxmox VE, and the guest has to grow its filesystem anyway; a template's disk settings would otherwise show as drift. |
| `cloud_init`, IP addresses, DNS, snippets | Cloud-init applies them on the first boot only. |
| `node_name` | VMs are migrated in Proxmox VE (HA, maintenance); a changed node would destroy and recreate the VM. |
| `machine`, `vga` | Changing them needs a reboot and can break a running guest (NIC names, VXLAN checksums with newer QEMU machine types). |

Everything else (CPU, memory, NICs, tags, description, agent, startup, ...) is updated in place, with a reboot where Proxmox VE needs one.

### Rebuilding a VM

To apply new creation-only settings, replace the VM together with its snippets in one apply:

```sh
terraform apply \
  -replace='module.app01.proxmox_virtual_environment_vm.this' \
  -replace='module.app01.proxmox_virtual_environment_file.user_data[0]'
```

This **destroys the VM and its disks**.

## Upgrading from the homelab-infrastructure module

This module grew out of `terraform/modules/proxmox` in a homelab repository. A `moved` block takes over its user-data snippet (`user_data_cloud_config` → `user_data[0]`); the VM keeps its address (`proxmox_virtual_environment_vm.this`). Map the old inputs like this, and the plan shows no changes:

| Old | New |
|-----|-----|
| `image.clone_id` | `clone.vm_id` |
| `vm.node`, `vm.name`, `vm.vm_id`, `vm.description`, `vm.tags` | `node_name`, `name`, `vm_id`, `description`, `tags` |
| `vm.cpu`, `cpu.type` | `cpu.cores`, `cpu.type` (default is now `x86-64-v2-AES`; set `"host"` to keep the old one) |
| `vm.ram` | `memory.dedicated` |
| `vm.datastore`, `vm.disk_size` | `os_disk.datastore_id`, `os_disk.size` |
| `data_disks[*].datastore` | `data_disks[*].datastore_id` |
| `network.ip_address`, `network.gateway_address`, `network.vlan_id` | `network_devices[0].ipv4_address`, `.ipv4_gateway`, `.vlan_id` |
| `dns_servers` | `cloud_init.dns.servers` |
| `cloud_init_user_data` | `cloud_init.user_data` |
| `machine` | `machine` |

## Development

CI runs `terraform fmt`, `validate` (module and examples), TFLint, `terraform test` and `tofu test` (mocked provider, [`tests/`](tests)) and checks this README with terraform-docs. To update the reference below:

```sh
terraform-docs .
```

<!-- BEGIN_TF_DOCS -->
### Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | >= 0.98.0 |

### Providers

| Name | Version |
|------|---------|
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | >= 0.98.0 |

### Resources

| Name | Type |
|------|------|
| [proxmox_virtual_environment_file.meta_data](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_file.network_data](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_file.user_data](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_file.vendor_data](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_vm.this](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm) | resource |

### Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_name"></a> [name](#input\_name) | Name of the VM. Must be a valid DNS name; it is also the hostname in the generated cloud-config. | `string` | n/a | yes |
| <a name="input_node_name"></a> [node\_name](#input\_node\_name) | Proxmox VE node the VM is created on. Cloud-init snippets are uploaded to this node too. Creation-only: later changes are ignored (see README, "Creation-only settings"). | `string` | n/a | yes |
| <a name="input_agent"></a> [agent](#input\_agent) | QEMU guest agent. Enabled by default, which lets the module report the<br/>VM's IP addresses and shut it down cleanly. The guest must run<br/>qemu-guest-agent (the generated cloud-config installs it); without it,<br/>plans wait up to timeout for the agent.<br/><br/>- enabled: expose the agent device.<br/>- trim: run fstrim after moving a disk or migrating.<br/>- type: virtio or isa.<br/>- timeout: how long to wait for the agent, e.g. "15m". | <pre>object({<br/>    enabled = optional(bool, true)<br/>    trim    = optional(bool)<br/>    type    = optional(string)<br/>    timeout = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_bios"></a> [bios](#input\_bios) | Firmware: seabios or ovmf (UEFI). ovmf needs an efi\_disk; one with defaults is added when efi\_disk is null. | `string` | `"seabios"` | no |
| <a name="input_clone"></a> [clone](#input\_clone) | Clone the VM from an existing VM or template. Leave null to build the VM<br/>from scratch (an empty OS disk, or a cloud image via os\_disk.import\_from /<br/>os\_disk.file\_id). Creation-only: later changes are ignored.<br/><br/>- vm\_id: ID of the template to clone.<br/>- node\_name: node the template lives on, if it isn't node\_name.<br/>- datastore\_id: target datastore of the clone (default: the template's).<br/>- full: full clone (true) or linked clone (false).<br/>- retries: clone retries, for templates cloned many times in parallel. | <pre>object({<br/>    vm_id        = number<br/>    node_name    = optional(string)<br/>    datastore_id = optional(string)<br/>    full         = optional(bool, true)<br/>    retries      = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_cloud_init"></a> [cloud\_init](#input\_cloud\_init) | Cloud-init configuration. Applied by the guest on its first boot only, so<br/>the module ignores later changes (see README, "Creation-only settings").<br/><br/>Drive and network:<br/>- enabled: attach a cloud-init drive at all (false for images without<br/>  cloud-init).<br/>- datastore\_id: datastore of the cloud-init drive (default: the OS disk's).<br/>- interface: interface of the cloud-init drive, e.g. ide2 or scsi1.<br/>- dns: search domain and resolvers. IP addresses come from<br/>  network\_devices.<br/><br/>User data, three ways:<br/>1. user\_data: a complete cloud-config of your own, uploaded as a snippet.<br/>2. Default: a generated cloud-config, uploaded as a snippet. It sets the<br/>   hostname (and FQDN with dns.domain), installs packages (default:<br/>   qemu-guest-agent) and starts the agent, optionally upgrades packages,<br/>   creates username with ssh\_authorized\_keys and sudo (or adds the keys to<br/>   the image's default user if username is null), sets the timezone and<br/>   runs runcmd. cloud\_init\_extra\_config merges further top-level<br/>   cloud-config keys into it (write\_files, mounts, ...).<br/>3. use\_snippets = false: no snippet at all; Proxmox VE's own user account<br/>   settings (username, ssh\_authorized\_keys, password) are used instead.<br/>   Needs no SSH access from the provider to the node, but offers nothing<br/>   beyond the user account.<br/><br/>Snippets (ways 1 and 2, plus vendor\_data, meta\_data and network\_data) are<br/>uploaded to snippets\_datastore\_id on node\_name, which must allow the<br/>"snippets" content type. The bpg/proxmox provider uploads them over SSH,<br/>so its ssh block must be configured. | <pre>object({<br/>    enabled      = optional(bool, true)<br/>    datastore_id = optional(string)<br/>    interface    = optional(string)<br/>    dns = optional(object({<br/>      domain  = optional(string)<br/>      servers = optional(list(string), [])<br/>    }), {})<br/><br/>    use_snippets          = optional(bool, true)<br/>    snippets_datastore_id = optional(string, "local")<br/>    user_data             = optional(string)<br/>    vendor_data           = optional(string)<br/>    meta_data             = optional(string)<br/>    network_data          = optional(string)<br/><br/>    # Generated cloud-config (and, with use_snippets = false, the native user account)<br/>    username            = optional(string)<br/>    ssh_authorized_keys = optional(list(string), [])<br/>    packages            = optional(list(string), ["qemu-guest-agent"])<br/>    package_upgrade     = optional(bool, true)<br/>    timezone            = optional(string)<br/>    runcmd              = optional(list(string), [])<br/>  })</pre> | `{}` | no |
| <a name="input_cloud_init_extra_config"></a> [cloud\_init\_extra\_config](#input\_cloud\_init\_extra\_config) | Extra top-level keys merged into the generated cloud-config (not used with cloud\_init.user\_data), e.g. { write\_files = [...], mounts = [...] }. A key set here replaces the generated one. | `any` | `{}` | no |
| <a name="input_cloud_init_password"></a> [cloud\_init\_password](#input\_cloud\_init\_password) | Password for cloud\_init.username (or the image's default user if username is null). Prefer SSH keys; null leaves password login locked. Stored in the snippet or the VM config in plain text. | `string` | `null` | no |
| <a name="input_cpu"></a> [cpu](#input\_cpu) | CPU configuration.<br/><br/>- cores / sockets: vCPU topology.<br/>- type: CPU model. The default x86-64-v2-AES runs on any x86-64-v2 host and<br/>  allows live migration between different CPUs; "host" passes the host CPU<br/>  through (fastest, but migration only between identical CPUs).<br/>- flags: extra CPU flags, e.g. ["+aes"].<br/>- numa: enable NUMA.<br/>- units: CPU weight relative to other VMs.<br/>- limit: CPU usage limit (0 = no limit).<br/>- architecture: x86\_64 or aarch64 (aarch64 needs root@pam). | <pre>object({<br/>    cores        = optional(number, 2)<br/>    sockets      = optional(number)<br/>    type         = optional(string, "x86-64-v2-AES")<br/>    flags        = optional(list(string))<br/>    numa         = optional(bool)<br/>    units        = optional(number)<br/>    limit        = optional(number)<br/>    architecture = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_data_disks"></a> [data\_disks](#input\_data\_disks) | Additional disks. interface defaults to the OS disk's bus with the next<br/>free index (virtio1, virtio2, ... for a virtio0 OS disk, i.e. /dev/vdb,<br/>/dev/vdc, ... in the guest); datastore\_id defaults to the OS disk's.<br/>Creation-only: later changes are ignored. | <pre>list(object({<br/>    size         = number<br/>    datastore_id = optional(string)<br/>    interface    = optional(string)<br/>    file_format  = optional(string)<br/>    cache        = optional(string)<br/>    aio          = optional(string)<br/>    discard      = optional(string, "on")<br/>    iothread     = optional(bool, true)<br/>    ssd          = optional(bool)<br/>    backup       = optional(bool)<br/>    replicate    = optional(bool)<br/>    serial       = optional(string)<br/>  }))</pre> | `[]` | no |
| <a name="input_description"></a> [description](#input\_description) | Description shown in the Proxmox VE UI (Notes). Markdown is rendered. | `string` | `null` | no |
| <a name="input_efi_disk"></a> [efi\_disk](#input\_efi\_disk) | EFI vars disk for bios = "ovmf". type 4m with pre\_enrolled\_keys enables Secure Boot. datastore\_id defaults to the OS disk's datastore. | <pre>object({<br/>    datastore_id      = optional(string)<br/>    type              = optional(string, "4m")<br/>    file_format       = optional(string)<br/>    pre_enrolled_keys = optional(bool, false)<br/>  })</pre> | `null` | no |
| <a name="input_hostpci"></a> [hostpci](#input\_hostpci) | PCI(e) passthrough devices. device is hostpci0..hostpci15; set either a resource mapping (mapping) or a raw PCI ID (id, needs root@pam password auth). | <pre>list(object({<br/>    device  = string<br/>    mapping = optional(string)<br/>    id      = optional(string)<br/>    pcie    = optional(bool)<br/>    rombar  = optional(bool)<br/>    xvga    = optional(bool)<br/>    mdev    = optional(string)<br/>  }))</pre> | `[]` | no |
| <a name="input_machine"></a> [machine](#input\_machine) | QEMU machine type, e.g. pc, q35 or a pinned version such as pc-i440fx-10.1. Null uses the Proxmox VE default (pc). Creation-only: later changes are ignored. | `string` | `null` | no |
| <a name="input_memory"></a> [memory](#input\_memory) | Memory in MiB.<br/><br/>- dedicated: memory the VM gets.<br/>- floating: minimum memory with ballooning; null or 0 disables the<br/>  balloon device, the same value as dedicated enables ballooning.<br/>- shared: shared memory. | <pre>object({<br/>    dedicated = optional(number, 2048)<br/>    floating  = optional(number)<br/>    shared    = optional(number)<br/>  })</pre> | `{}` | no |
| <a name="input_network_devices"></a> [network\_devices](#input\_network\_devices) | Network interfaces, in order (net0, net1, ...). Each one also carries its<br/>cloud-init IP configuration:<br/><br/>- ipv4\_address: "dhcp" (default), a CIDR such as "192.0.2.10/24", or<br/>  "none" to leave IPv4 unconfigured.<br/>- ipv4\_gateway: gateway for a static address.<br/>- ipv6\_address: "dhcp", "auto" (SLAAC), a CIDR, or null (default).<br/>- ipv6\_gateway: gateway for a static address.<br/><br/>Device settings: bridge (default vmbr0), vlan\_id, model (virtio, e1000,<br/>...), mac\_address, firewall, mtu (1 = bridge MTU), queues, rate\_limit<br/>(MB/s), trunks ("10;20"), disconnected. | <pre>list(object({<br/>    bridge       = optional(string, "vmbr0")<br/>    vlan_id      = optional(number)<br/>    model        = optional(string)<br/>    mac_address  = optional(string)<br/>    firewall     = optional(bool)<br/>    mtu          = optional(number)<br/>    queues       = optional(number)<br/>    rate_limit   = optional(number)<br/>    trunks       = optional(string)<br/>    disconnected = optional(bool)<br/><br/>    ipv4_address = optional(string, "dhcp")<br/>    ipv4_gateway = optional(string)<br/>    ipv6_address = optional(string)<br/>    ipv6_gateway = optional(string)<br/>  }))</pre> | <pre>[<br/>  {}<br/>]</pre> | no |
| <a name="input_on_boot"></a> [on\_boot](#input\_on\_boot) | Start the VM when its node boots. | `bool` | `true` | no |
| <a name="input_operating_system_type"></a> [operating\_system\_type](#input\_operating\_system\_type) | Guest OS type, which tunes Proxmox VE defaults: l26 (Linux 2.6 - 6.x), win11, win10, other, ... | `string` | `"l26"` | no |
| <a name="input_os_disk"></a> [os\_disk](#input\_os\_disk) | Boot disk. With clone set, this resizes and configures the template's disk<br/>on the same interface. Without clone, the disk is created empty, or from a<br/>cloud image with import\_from (an "import" content file, uncompressed) or<br/>file\_id (e.g. an .img in "iso" content). Creation-only: later changes are<br/>ignored, so resize disks in Proxmox VE (and grow the filesystem in the guest).<br/><br/>- interface: virtio0, scsi0, sata0, ...<br/>- size: size in GiB.<br/>- cache: none, writethrough, writeback, directsync, unsafe.<br/>- discard: "on" passes TRIM to thin storage.<br/>- ssd: SSD emulation (scsi/sata only). | <pre>object({<br/>    datastore_id = optional(string, "local-lvm")<br/>    interface    = optional(string, "virtio0")<br/>    size         = optional(number, 20)<br/>    file_format  = optional(string)<br/>    import_from  = optional(string)<br/>    file_id      = optional(string)<br/>    cache        = optional(string)<br/>    aio          = optional(string)<br/>    discard      = optional(string, "on")<br/>    iothread     = optional(bool, true)<br/>    ssd          = optional(bool)<br/>    backup       = optional(bool)<br/>    replicate    = optional(bool)<br/>    serial       = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_pool_id"></a> [pool\_id](#input\_pool\_id) | Resource pool to add the VM to. | `string` | `null` | no |
| <a name="input_protection"></a> [protection](#input\_protection) | Set the Proxmox VE protection flag, which blocks removing the VM and its disks. Null keeps the provider default (false). | `bool` | `null` | no |
| <a name="input_scsi_hardware"></a> [scsi\_hardware](#input\_scsi\_hardware) | SCSI controller model, e.g. virtio-scsi-single (needed for iothread on SCSI disks). Null uses the Proxmox VE default (virtio-scsi-pci). | `string` | `null` | no |
| <a name="input_serial_devices"></a> [serial\_devices](#input\_serial\_devices) | Serial devices, e.g. [{ device = "socket" }] for a serial console (many cloud images expect one). | <pre>list(object({<br/>    device = optional(string, "socket")<br/>  }))</pre> | `[]` | no |
| <a name="input_started"></a> [started](#input\_started) | Whether the VM should be running. Null keeps the provider default (true). | `bool` | `null` | no |
| <a name="input_startup"></a> [startup](#input\_startup) | Boot order on node start: order (lower first), up\_delay and down\_delay in seconds. | <pre>object({<br/>    order      = optional(number)<br/>    up_delay   = optional(number)<br/>    down_delay = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_stop_on_destroy"></a> [stop\_on\_destroy](#input\_stop\_on\_destroy) | Stop (power off) instead of shutting down the VM on destroy. Useful for guests without a working guest agent or ACPI. Null keeps the provider default (false). | `bool` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags of the VM (Proxmox VE stores and shows them sorted). | `list(string)` | `[]` | no |
| <a name="input_tpm_state"></a> [tpm\_state](#input\_tpm\_state) | TPM state disk (e.g. for Windows 11). datastore\_id defaults to the OS disk's datastore. | <pre>object({<br/>    datastore_id = optional(string)<br/>    version      = optional(string, "v2.0")<br/>  })</pre> | `null` | no |
| <a name="input_vga"></a> [vga](#input\_vga) | Display: type (std, serial0, virtio, qxl, none, ...) and memory in MiB. Use type = "serial0" together with a serial device for cloud images that log to the serial console. Null uses the Proxmox VE default (std). Creation-only: later changes are ignored. | <pre>object({<br/>    type   = optional(string)<br/>    memory = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_vm_id"></a> [vm\_id](#input\_vm\_id) | VM ID. Leave null to let Proxmox VE pick the next free ID. | `number` | `null` | no |

### Outputs

| Name | Description |
|------|-------------|
| <a name="output_id"></a> [id](#output\_id) | Terraform ID of the VM resource. |
| <a name="output_ipv4_address"></a> [ipv4\_address](#output\_ipv4\_address) | First IPv4 address that is not loopback or link-local: the configured static address, else the one the guest agent reports. Null if none is known yet. |
| <a name="output_ipv4_addresses"></a> [ipv4\_addresses](#output\_ipv4\_addresses) | IPv4 addresses per interface reported by the guest agent, in the order of network\_interface\_names (empty without the agent). |
| <a name="output_ipv6_addresses"></a> [ipv6\_addresses](#output\_ipv6\_addresses) | IPv6 addresses per interface reported by the guest agent, in the order of network\_interface\_names (empty without the agent). |
| <a name="output_mac_addresses"></a> [mac\_addresses](#output\_mac\_addresses) | MAC addresses, from the guest agent or else the network device configuration. |
| <a name="output_name"></a> [name](#output\_name) | Name of the VM. |
| <a name="output_network_interface_names"></a> [network\_interface\_names](#output\_network\_interface\_names) | Interface names reported by the guest agent (empty without the agent). |
| <a name="output_node_name"></a> [node\_name](#output\_node\_name) | Node the VM was created on (later migrations are not tracked). |
| <a name="output_user_data"></a> [user\_data](#output\_user\_data) | The cloud-config handed to the VM as user-data snippet (null without snippets). Sensitive, as it may hold a password. |
| <a name="output_user_data_file_id"></a> [user\_data\_file\_id](#output\_user\_data\_file\_id) | ID of the user-data snippet (e.g. local:snippets/vm-100-user-data.yaml), or null without snippets. |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | VM ID (the one Proxmox VE picked, if vm\_id was null). |
<!-- END_TF_DOCS -->

## License

[MIT](LICENSE)
