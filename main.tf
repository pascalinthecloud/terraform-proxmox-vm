resource "proxmox_virtual_environment_vm" "this" {
  node_name   = var.node_name
  vm_id       = var.vm_id
  name        = var.name
  description = var.description
  tags        = var.tags
  pool_id     = var.pool_id

  on_boot         = var.on_boot
  started         = var.started
  protection      = var.protection
  stop_on_destroy = var.stop_on_destroy

  bios          = var.bios
  machine       = var.machine
  scsi_hardware = var.scsi_hardware

  dynamic "clone" {
    for_each = var.clone != null ? [var.clone] : []
    content {
      vm_id        = clone.value.vm_id
      node_name    = clone.value.node_name
      datastore_id = clone.value.datastore_id
      full         = clone.value.full
      retries      = clone.value.retries
    }
  }

  dynamic "startup" {
    for_each = var.startup != null ? [var.startup] : []
    content {
      order      = startup.value.order
      up_delay   = startup.value.up_delay
      down_delay = startup.value.down_delay
    }
  }

  agent {
    enabled = var.agent.enabled
    trim    = var.agent.trim
    type    = var.agent.type
    timeout = var.agent.timeout
  }

  cpu {
    cores        = var.cpu.cores
    sockets      = var.cpu.sockets
    type         = var.cpu.type
    flags        = var.cpu.flags
    numa         = var.cpu.numa
    units        = var.cpu.units
    limit        = var.cpu.limit
    architecture = var.cpu.architecture
  }

  memory {
    dedicated = var.memory.dedicated
    floating  = var.memory.floating
    shared    = var.memory.shared
  }

  operating_system {
    type = var.operating_system_type
  }

  dynamic "vga" {
    for_each = var.vga != null ? [var.vga] : []
    content {
      type   = vga.value.type
      memory = vga.value.memory
    }
  }

  dynamic "serial_device" {
    for_each = var.serial_devices
    content {
      device = serial_device.value.device
    }
  }

  dynamic "efi_disk" {
    for_each = local.efi_disks
    content {
      datastore_id      = coalesce(efi_disk.value.datastore_id, var.os_disk.datastore_id)
      type              = efi_disk.value.type
      file_format       = efi_disk.value.file_format
      pre_enrolled_keys = efi_disk.value.pre_enrolled_keys
    }
  }

  dynamic "tpm_state" {
    for_each = var.tpm_state != null ? [var.tpm_state] : []
    content {
      datastore_id = coalesce(tpm_state.value.datastore_id, var.os_disk.datastore_id)
      version      = tpm_state.value.version
    }
  }

  dynamic "hostpci" {
    for_each = var.hostpci
    content {
      device  = hostpci.value.device
      mapping = hostpci.value.mapping
      id      = hostpci.value.id
      pcie    = hostpci.value.pcie
      rombar  = hostpci.value.rombar
      xvga    = hostpci.value.xvga
      mdev    = hostpci.value.mdev
    }
  }

  disk {
    datastore_id = var.os_disk.datastore_id
    interface    = var.os_disk.interface
    size         = var.os_disk.size
    file_format  = var.os_disk.file_format
    import_from  = var.os_disk.import_from
    file_id      = var.os_disk.file_id
    cache        = var.os_disk.cache
    aio          = var.os_disk.aio
    discard      = var.os_disk.discard
    iothread     = var.os_disk.iothread
    ssd          = var.os_disk.ssd
    backup       = var.os_disk.backup
    replicate    = var.os_disk.replicate
    serial       = var.os_disk.serial
  }

  dynamic "disk" {
    for_each = local.data_disks
    content {
      datastore_id = disk.value.datastore_id
      interface    = disk.value.interface
      size         = disk.value.size
      file_format  = disk.value.file_format
      cache        = disk.value.cache
      aio          = disk.value.aio
      discard      = disk.value.discard
      iothread     = disk.value.iothread
      ssd          = disk.value.ssd
      backup       = disk.value.backup
      replicate    = disk.value.replicate
      serial       = disk.value.serial
    }
  }

  dynamic "network_device" {
    for_each = var.network_devices
    content {
      bridge       = network_device.value.bridge
      vlan_id      = network_device.value.vlan_id
      model        = network_device.value.model
      mac_address  = network_device.value.mac_address
      firewall     = network_device.value.firewall
      mtu          = network_device.value.mtu
      queues       = network_device.value.queues
      rate_limit   = network_device.value.rate_limit
      trunks       = network_device.value.trunks
      disconnected = network_device.value.disconnected
    }
  }

  dynamic "initialization" {
    for_each = local.ci.enabled ? [1] : []
    content {
      datastore_id = coalesce(local.ci.datastore_id, var.os_disk.datastore_id)
      interface    = local.ci.interface

      dynamic "dns" {
        for_each = local.ci.dns.domain != null || length(local.ci.dns.servers) > 0 ? [local.ci.dns] : []
        content {
          domain  = dns.value.domain
          servers = length(dns.value.servers) > 0 ? dns.value.servers : null
        }
      }

      # One ip_config per network device, in the same order. network_data
      # replaces them (the two conflict).
      dynamic "ip_config" {
        for_each = local.ci.network_data == null ? var.network_devices : []
        content {
          dynamic "ipv4" {
            for_each = ip_config.value.ipv4_address != "none" ? [1] : []
            content {
              address = ip_config.value.ipv4_address
              gateway = ip_config.value.ipv4_gateway
            }
          }
          dynamic "ipv6" {
            for_each = ip_config.value.ipv6_address != null ? [1] : []
            content {
              address = ip_config.value.ipv6_address
              gateway = ip_config.value.ipv6_gateway
            }
          }
        }
      }

      # Without snippets: Proxmox VE's own user account settings.
      dynamic "user_account" {
        for_each = !local.ci.use_snippets && (local.ci.username != null || length(local.ci.ssh_authorized_keys) > 0 || local.has_password) ? [1] : []
        content {
          username = local.ci.username
          keys     = local.ci.ssh_authorized_keys
          password = var.cloud_init_password
        }
      }

      user_data_file_id    = one(proxmox_virtual_environment_file.user_data[*].id)
      vendor_data_file_id  = one(proxmox_virtual_environment_file.vendor_data[*].id)
      meta_data_file_id    = one(proxmox_virtual_environment_file.meta_data[*].id)
      network_data_file_id = one(proxmox_virtual_environment_file.network_data[*].id)
    }
  }

  lifecycle {
    # Settings that only matter when the VM is created:
    # - clone: a different template (e.g. after moving the VM to another node)
    #   must not rebuild the VM.
    # - disk: disks are resized and moved in Proxmox VE, and the guest grows
    #   its filesystem; a cloned template's disk settings would show as drift.
    # - initialization: cloud-init runs on the first boot only.
    # - node_name: VMs are migrated in Proxmox VE (HA, maintenance); a changed
    #   node would otherwise destroy and recreate the VM.
    # - machine, vga: changing them needs a reboot and can break a running
    #   guest (e.g. NIC names, VXLAN checksums with newer QEMU machine types).
    # To apply any of these, rebuild the VM with -replace (README).
    ignore_changes = [disk, vga, machine, node_name, initialization, clone]
  }
}
