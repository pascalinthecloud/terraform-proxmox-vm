################################################################################
# Identity and placement
################################################################################

variable "name" {
  description = "Name of the VM. Must be a valid DNS name; it is also the hostname in the generated cloud-config."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(\\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$", var.name))
    error_message = "name must be a valid DNS name (letters, digits and hyphens, labels separated by dots)."
  }
}

variable "node_name" {
  description = "Proxmox VE node the VM is created on. Cloud-init snippets are uploaded to this node too. Creation-only: later changes are ignored (see README, \"Creation-only settings\")."
  type        = string
}

variable "vm_id" {
  description = "VM ID. Leave null to let Proxmox VE pick the next free ID."
  type        = number
  default     = null

  validation {
    condition     = var.vm_id == null || try(var.vm_id >= 100 && var.vm_id <= 999999999 && floor(var.vm_id) == var.vm_id, false)
    error_message = "vm_id must be a whole number between 100 and 999999999."
  }
}

variable "description" {
  description = "Description shown in the Proxmox VE UI (Notes). Markdown is rendered."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags of the VM (Proxmox VE stores and shows them sorted)."
  type        = list(string)
  default     = []
}

variable "pool_id" {
  description = "Resource pool to add the VM to."
  type        = string
  default     = null
}

################################################################################
# Source: clone a template, or build from a (cloud) image / empty disk
################################################################################

variable "clone" {
  description = <<-EOT
    Clone the VM from an existing VM or template. Leave null to build the VM
    from scratch (an empty OS disk, or a cloud image via os_disk.import_from /
    os_disk.file_id). Creation-only: later changes are ignored.

    - vm_id: ID of the template to clone.
    - node_name: node the template lives on, if it isn't node_name.
    - datastore_id: target datastore of the clone (default: the template's).
    - full: full clone (true) or linked clone (false).
    - retries: clone retries, for templates cloned many times in parallel.
  EOT
  type = object({
    vm_id        = number
    node_name    = optional(string)
    datastore_id = optional(string)
    full         = optional(bool, true)
    retries      = optional(number)
  })
  default = null
}

################################################################################
# Hardware
################################################################################

variable "cpu" {
  description = <<-EOT
    CPU configuration.

    - cores / sockets: vCPU topology.
    - type: CPU model. The default x86-64-v2-AES runs on any x86-64-v2 host and
      allows live migration between different CPUs; "host" passes the host CPU
      through (fastest, but migration only between identical CPUs).
    - flags: extra CPU flags, e.g. ["+aes"].
    - numa: enable NUMA.
    - units: CPU weight relative to other VMs.
    - limit: CPU usage limit (0 = no limit).
    - architecture: x86_64 or aarch64 (aarch64 needs root@pam).
  EOT
  type = object({
    cores        = optional(number, 2)
    sockets      = optional(number)
    type         = optional(string, "x86-64-v2-AES")
    flags        = optional(list(string))
    numa         = optional(bool)
    units        = optional(number)
    limit        = optional(number)
    architecture = optional(string)
  })
  default = {}
}

variable "memory" {
  description = <<-EOT
    Memory in MiB.

    - dedicated: memory the VM gets.
    - floating: minimum memory with ballooning; null or 0 disables the
      balloon device, the same value as dedicated enables ballooning.
    - shared: shared memory.
  EOT
  type = object({
    dedicated = optional(number, 2048)
    floating  = optional(number)
    shared    = optional(number)
  })
  default = {}
}

variable "bios" {
  description = "Firmware: seabios or ovmf (UEFI). ovmf needs an efi_disk; one with defaults is added when efi_disk is null."
  type        = string
  default     = "seabios"

  validation {
    condition     = contains(["seabios", "ovmf"], var.bios)
    error_message = "bios must be seabios or ovmf."
  }
}

variable "machine" {
  description = "QEMU machine type, e.g. pc, q35 or a pinned version such as pc-i440fx-10.1. Null uses the Proxmox VE default (pc). Creation-only: later changes are ignored."
  type        = string
  default     = null
}

variable "operating_system_type" {
  description = "Guest OS type, which tunes Proxmox VE defaults: l26 (Linux 2.6 - 6.x), win11, win10, other, ..."
  type        = string
  default     = "l26"
}

variable "scsi_hardware" {
  description = "SCSI controller model, e.g. virtio-scsi-single (needed for iothread on SCSI disks). Null uses the Proxmox VE default (virtio-scsi-pci)."
  type        = string
  default     = null
}

variable "agent" {
  description = <<-EOT
    QEMU guest agent. Enabled by default, which lets the module report the
    VM's IP addresses and shut it down cleanly. The guest must run
    qemu-guest-agent (the generated cloud-config installs it); without it,
    plans wait up to timeout for the agent.

    - enabled: expose the agent device.
    - trim: run fstrim after moving a disk or migrating.
    - type: virtio or isa.
    - timeout: how long to wait for the agent, e.g. "15m".
  EOT
  type = object({
    enabled = optional(bool, true)
    trim    = optional(bool)
    type    = optional(string)
    timeout = optional(string)
  })
  default = {}
}

variable "vga" {
  description = "Display: type (std, serial0, virtio, qxl, none, ...) and memory in MiB. Use type = \"serial0\" together with a serial device for cloud images that log to the serial console. Null uses the Proxmox VE default (std). Creation-only: later changes are ignored."
  type = object({
    type   = optional(string)
    memory = optional(number)
  })
  default = null
}

variable "serial_devices" {
  description = "Serial devices, e.g. [{ device = \"socket\" }] for a serial console (many cloud images expect one)."
  type = list(object({
    device = optional(string, "socket")
  }))
  default = []
}

variable "efi_disk" {
  description = "EFI vars disk for bios = \"ovmf\". type 4m with pre_enrolled_keys enables Secure Boot. datastore_id defaults to the OS disk's datastore."
  type = object({
    datastore_id      = optional(string)
    type              = optional(string, "4m")
    file_format       = optional(string)
    pre_enrolled_keys = optional(bool, false)
  })
  default = null
}

variable "tpm_state" {
  description = "TPM state disk (e.g. for Windows 11). datastore_id defaults to the OS disk's datastore."
  type = object({
    datastore_id = optional(string)
    version      = optional(string, "v2.0")
  })
  default = null
}

variable "hostpci" {
  description = "PCI(e) passthrough devices. device is hostpci0..hostpci15; set either a resource mapping (mapping) or a raw PCI ID (id, needs root@pam password auth)."
  type = list(object({
    device  = string
    mapping = optional(string)
    id      = optional(string)
    pcie    = optional(bool)
    rombar  = optional(bool)
    xvga    = optional(bool)
    mdev    = optional(string)
  }))
  default = []

  validation {
    condition     = alltrue([for h in var.hostpci : can(regex("^hostpci([0-9]|1[0-5])$", h.device)) && ((h.mapping == null) != (h.id == null))])
    error_message = "Each hostpci entry needs device hostpci0..hostpci15 and exactly one of mapping or id."
  }
}

################################################################################
# Disks
################################################################################

variable "os_disk" {
  description = <<-EOT
    Boot disk. With clone set, this resizes and configures the template's disk
    on the same interface. Without clone, the disk is created empty, or from a
    cloud image with import_from (an "import" content file, uncompressed) or
    file_id (e.g. an .img in "iso" content). Creation-only: later changes are
    ignored, so resize disks in Proxmox VE (and grow the filesystem in the guest).

    - interface: virtio0, scsi0, sata0, ...
    - size: size in GiB.
    - cache: none, writethrough, writeback, directsync, unsafe.
    - discard: "on" passes TRIM to thin storage.
    - ssd: SSD emulation (scsi/sata only).
  EOT
  type = object({
    datastore_id = optional(string, "local-lvm")
    interface    = optional(string, "virtio0")
    size         = optional(number, 20)
    file_format  = optional(string)
    import_from  = optional(string)
    file_id      = optional(string)
    cache        = optional(string)
    aio          = optional(string)
    discard      = optional(string, "on")
    iothread     = optional(bool, true)
    ssd          = optional(bool)
    backup       = optional(bool)
    replicate    = optional(bool)
    serial       = optional(string)
  })
  default = {}

  validation {
    condition     = can(regex("^(virtio|scsi|sata|ide)[0-9]+$", var.os_disk.interface))
    error_message = "os_disk.interface must look like virtio0, scsi0, sata0 or ide0."
  }

  validation {
    condition     = !(var.os_disk.import_from != null && var.os_disk.file_id != null)
    error_message = "Set only one of os_disk.import_from and os_disk.file_id."
  }
}

variable "data_disks" {
  description = <<-EOT
    Additional disks. interface defaults to the OS disk's bus with the next
    free index (virtio1, virtio2, ... for a virtio0 OS disk, i.e. /dev/vdb,
    /dev/vdc, ... in the guest); datastore_id defaults to the OS disk's.
    Creation-only: later changes are ignored.
  EOT
  type = list(object({
    size         = number
    datastore_id = optional(string)
    interface    = optional(string)
    file_format  = optional(string)
    cache        = optional(string)
    aio          = optional(string)
    discard      = optional(string, "on")
    iothread     = optional(bool, true)
    ssd          = optional(bool)
    backup       = optional(bool)
    replicate    = optional(bool)
    serial       = optional(string)
  }))
  default = []

  validation {
    condition     = alltrue([for d in var.data_disks : d.interface == null || can(regex("^(virtio|scsi|sata|ide)[0-9]+$", d.interface))])
    error_message = "data_disks[*].interface must look like virtio1, scsi1, sata1 or ide1."
  }
}

################################################################################
# Network
################################################################################

variable "network_devices" {
  description = <<-EOT
    Network interfaces, in order (net0, net1, ...). Each one also carries its
    cloud-init IP configuration:

    - ipv4_address: "dhcp" (default), a CIDR such as "192.0.2.10/24", or null
      to leave IPv4 unconfigured.
    - ipv4_gateway: gateway for a static address.
    - ipv6_address: "dhcp", "auto" (SLAAC), a CIDR, or null (default).
    - ipv6_gateway: gateway for a static address.

    Device settings: bridge (default vmbr0), vlan_id, model (virtio, e1000,
    ...), mac_address, firewall, mtu (1 = bridge MTU), queues, rate_limit
    (MB/s), trunks ("10;20"), disconnected.
  EOT
  type = list(object({
    bridge       = optional(string, "vmbr0")
    vlan_id      = optional(number)
    model        = optional(string)
    mac_address  = optional(string)
    firewall     = optional(bool)
    mtu          = optional(number)
    queues       = optional(number)
    rate_limit   = optional(number)
    trunks       = optional(string)
    disconnected = optional(bool)

    ipv4_address = optional(string, "dhcp")
    ipv4_gateway = optional(string)
    ipv6_address = optional(string)
    ipv6_gateway = optional(string)
  }))
  default = [{}]

  validation {
    condition = alltrue([
      for n in var.network_devices :
      n.ipv4_address == null || n.ipv4_address == "dhcp" || can(cidrhost(n.ipv4_address, 0))
    ])
    error_message = "network_devices[*].ipv4_address must be \"dhcp\", an IPv4 CIDR such as \"192.0.2.10/24\", or null."
  }

  validation {
    condition = alltrue([
      for n in var.network_devices :
      n.ipv4_gateway == null || (n.ipv4_address != null && n.ipv4_address != "dhcp")
    ])
    error_message = "network_devices[*].ipv4_gateway needs a static ipv4_address (not dhcp)."
  }

  validation {
    condition = alltrue([
      for n in var.network_devices :
      n.ipv6_gateway == null || (n.ipv6_address != null && !contains(["dhcp", "auto"], coalesce(n.ipv6_address, "-")))
    ])
    error_message = "network_devices[*].ipv6_gateway needs a static ipv6_address (not dhcp or auto)."
  }
}

################################################################################
# Cloud-init
################################################################################

variable "cloud_init" {
  description = <<-EOT
    Cloud-init configuration. Applied by the guest on its first boot only, so
    the module ignores later changes (see README, "Creation-only settings").

    Drive and network:
    - enabled: attach a cloud-init drive at all (false for images without
      cloud-init).
    - datastore_id: datastore of the cloud-init drive (default: the OS disk's).
    - interface: interface of the cloud-init drive, e.g. ide2 or scsi1.
    - dns: search domain and resolvers. IP addresses come from
      network_devices.

    User data, three ways:
    1. user_data: a complete cloud-config of your own, uploaded as a snippet.
    2. Default: a generated cloud-config, uploaded as a snippet. It sets the
       hostname (and FQDN with dns.domain), installs packages (default:
       qemu-guest-agent) and starts the agent, optionally upgrades packages,
       creates username with ssh_authorized_keys and sudo (or adds the keys to
       the image's default user if username is null), sets the timezone and
       runs runcmd. cloud_init_extra_config merges further top-level
       cloud-config keys into it (write_files, mounts, ...).
    3. use_snippets = false: no snippet at all; Proxmox VE's own user account
       settings (username, ssh_authorized_keys, password) are used instead.
       Needs no SSH access from the provider to the node, but offers nothing
       beyond the user account.

    Snippets (ways 1 and 2, plus vendor_data, meta_data and network_data) are
    uploaded to snippets_datastore_id on node_name, which must allow the
    "snippets" content type. The bpg/proxmox provider uploads them over SSH,
    so its ssh block must be configured.
  EOT
  type = object({
    enabled      = optional(bool, true)
    datastore_id = optional(string)
    interface    = optional(string)
    dns = optional(object({
      domain  = optional(string)
      servers = optional(list(string), [])
    }), {})

    use_snippets          = optional(bool, true)
    snippets_datastore_id = optional(string, "local")
    user_data             = optional(string)
    vendor_data           = optional(string)
    meta_data             = optional(string)
    network_data          = optional(string)

    # Generated cloud-config (and, with use_snippets = false, the native user account)
    username            = optional(string)
    ssh_authorized_keys = optional(list(string), [])
    packages            = optional(list(string), ["qemu-guest-agent"])
    package_upgrade     = optional(bool, true)
    timezone            = optional(string)
    runcmd              = optional(list(string), [])
  })
  default = {}

  validation {
    condition     = var.cloud_init.use_snippets || (var.cloud_init.user_data == null && var.cloud_init.vendor_data == null && var.cloud_init.meta_data == null && var.cloud_init.network_data == null)
    error_message = "cloud_init.user_data, vendor_data, meta_data and network_data are snippets: they need cloud_init.use_snippets = true."
  }

  validation {
    condition     = var.cloud_init.user_data == null || startswith(trimspace(coalesce(var.cloud_init.user_data, "-")), "#")
    error_message = "cloud_init.user_data must start with a header line such as \"#cloud-config\" (or \"#!\" for a script)."
  }
}

variable "cloud_init_extra_config" {
  description = "Extra top-level keys merged into the generated cloud-config (not used with cloud_init.user_data), e.g. { write_files = [...], mounts = [...] }. A key set here replaces the generated one."
  type        = any
  default     = {}
}

variable "cloud_init_password" {
  description = "Password for cloud_init.username (or the image's default user if username is null). Prefer SSH keys; null leaves password login locked. Stored in the snippet or the VM config in plain text."
  type        = string
  default     = null
  sensitive   = true
}

################################################################################
# Lifecycle and behaviour
################################################################################

variable "on_boot" {
  description = "Start the VM when its node boots."
  type        = bool
  default     = true
}

variable "started" {
  description = "Whether the VM should be running. Null keeps the provider default (true)."
  type        = bool
  default     = null
}

variable "startup" {
  description = "Boot order on node start: order (lower first), up_delay and down_delay in seconds."
  type = object({
    order      = optional(number)
    up_delay   = optional(number)
    down_delay = optional(number)
  })
  default = null
}

variable "protection" {
  description = "Set the Proxmox VE protection flag, which blocks removing the VM and its disks. Null keeps the provider default (false)."
  type        = bool
  default     = null
}

variable "stop_on_destroy" {
  description = "Stop (power off) instead of shutting down the VM on destroy. Useful for guests without a working guest agent or ACPI. Null keeps the provider default (false)."
  type        = bool
  default     = null
}
