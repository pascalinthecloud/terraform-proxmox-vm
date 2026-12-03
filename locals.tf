locals {
  ci = var.cloud_init

  # Snippet file names: vm-<id>-user-data.yaml, or <name>-user-data.yaml when
  # Proxmox VE picks the ID.
  snippet_prefix = var.vm_id != null ? "vm-${var.vm_id}" : var.name

  # One snippet per kind; user-data is always a snippet when snippets are on
  # (custom or generated), the others only when given.
  snippets_enabled = local.ci.enabled && local.ci.use_snippets

  ################################################################################
  # Generated cloud-config
  ################################################################################

  fqdn = local.ci.dns.domain != null ? "${var.name}.${local.ci.dns.domain}" : null

  # Whether a password is set is no secret; the password itself stays sensitive.
  has_password = nonsensitive(var.cloud_init_password != null)

  # The user to create. Without a username, keys and password go to the
  # image's default user instead (top-level ssh_authorized_keys / password).
  generated_user = local.ci.username == null ? null : merge(
    {
      name        = local.ci.username
      shell       = "/bin/bash"
      sudo        = "ALL=(ALL) NOPASSWD:ALL"
      lock_passwd = !local.has_password
    },
    length(local.ci.ssh_authorized_keys) > 0 ? { ssh_authorized_keys = local.ci.ssh_authorized_keys } : {},
    local.has_password ? { plain_text_passwd = var.cloud_init_password } : {},
  )

  runcmd = concat(
    contains(local.ci.packages, "qemu-guest-agent") ? ["systemctl enable --now qemu-guest-agent"] : [],
    local.ci.runcmd,
  )

  generated_cloud_config = merge(
    {
      hostname                   = var.name
      manage_etc_hosts           = true
      package_update             = true
      package_upgrade            = local.ci.package_upgrade
      package_reboot_if_required = local.ci.package_upgrade
    },
    local.fqdn != null ? { fqdn = local.fqdn } : {},
    length(local.ci.packages) > 0 ? { packages = local.ci.packages } : {},
    local.ci.timezone != null ? { timezone = local.ci.timezone } : {},
    local.generated_user != null ? { users = [local.generated_user] } : {},
    local.ci.username == null && length(local.ci.ssh_authorized_keys) > 0 ? { ssh_authorized_keys = local.ci.ssh_authorized_keys } : {},
    local.ci.username == null && local.has_password ? { password = var.cloud_init_password } : {},
    local.ci.username == null && local.has_password ? { chpasswd = { expire = false } } : {},
    length(local.runcmd) > 0 ? { runcmd = local.runcmd } : {},
    var.cloud_init_extra_config,
  )

  user_data = local.ci.user_data != null ? local.ci.user_data : "#cloud-config\n${yamlencode(local.generated_cloud_config)}"

  # First static IPv4 address, without prefix length (ipv4_address output).
  static_ipv4 = try(split("/", [for n in var.network_devices : n.ipv4_address if n.ipv4_address != null && n.ipv4_address != "dhcp"][0])[0], null)

  ################################################################################
  # Disks
  ################################################################################

  os_disk_bus   = regex("^[a-z]+", var.os_disk.interface)
  os_disk_index = tonumber(regex("[0-9]+$", var.os_disk.interface))

  data_disks = [
    for i, d in var.data_disks : merge(d, {
      interface    = coalesce(d.interface, "${local.os_disk_bus}${local.os_disk_index + i + 1}")
      datastore_id = coalesce(d.datastore_id, var.os_disk.datastore_id)
    })
  ]

  # bios = ovmf needs an EFI disk; add one with defaults if none is given.
  efi_disks = var.efi_disk != null ? [var.efi_disk] : (
    var.bios == "ovmf" ? [{ datastore_id = null, type = "4m", file_format = null, pre_enrolled_keys = false }] : []
  )
}
