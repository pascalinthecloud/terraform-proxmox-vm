# Unit tests with a mocked bpg/proxmox provider: no Proxmox VE needed.
# Run with `terraform test` or `tofu test`.
#
# Every run is a plan against an empty state, i.e. a fresh VM: after an
# apply, the module's ignore_changes would keep the first run's disks, clone
# and cloud-init in all later runs.

mock_provider "proxmox" {
  # The VM checks the snippet IDs' format; random mock IDs fail that.
  mock_resource "proxmox_virtual_environment_file" {
    defaults = {
      id = "local:snippets/mock.yaml"
    }
  }
}

variables {
  name      = "web01"
  node_name = "pve01"
}

run "defaults" {
  command = plan

  assert {
    condition     = length(proxmox_virtual_environment_file.user_data) == 1
    error_message = "A generated user-data snippet is expected by default."
  }

  assert {
    condition     = proxmox_virtual_environment_file.user_data[0].source_raw[0].file_name == "web01-user-data.yaml"
    error_message = "Without vm_id the snippet is named after the VM."
  }

  assert {
    condition     = startswith(proxmox_virtual_environment_file.user_data[0].source_raw[0].data, "#cloud-config\n")
    error_message = "The generated user-data must start with #cloud-config."
  }

  assert {
    condition = (
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).hostname == "web01" &&
      contains(yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).packages, "qemu-guest-agent") &&
      contains(yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).runcmd, "systemctl enable --now qemu-guest-agent")
    )
    error_message = "The generated cloud-config must set the hostname and install and start the guest agent."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.cpu[0].type == "x86-64-v2-AES" && proxmox_virtual_environment_vm.this.cpu[0].cores == 2
    error_message = "Unexpected CPU defaults."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.disk[0].interface == "virtio0" && proxmox_virtual_environment_vm.this.disk[0].size == 20
    error_message = "Unexpected OS disk defaults."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.network_device[0].bridge == "vmbr0"
    error_message = "The default NIC must be on vmbr0."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].ip_config[0].ipv4[0].address == "dhcp"
    error_message = "The default NIC must use DHCP."
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.efi_disk) == 0 && length(proxmox_virtual_environment_vm.this.clone) == 0
    error_message = "No EFI disk and no clone are expected by default."
  }
}

run "clone_static_ip_and_data_disks" {
  command = plan

  variables {
    vm_id = 1234
    clone = { vm_id = 9000 }
    os_disk = {
      datastore_id = "fast"
      interface    = "scsi0"
      size         = 40
    }
    data_disks = [
      { size = 100 },
      { size = 200, datastore_id = "bulk" },
      { size = 10, interface = "sata0" },
    ]
    network_devices = [
      { vlan_id = 20, ipv4_address = "192.0.2.10/24", ipv4_gateway = "192.0.2.1" },
      { bridge = "vmbr1", ipv4_address = "none", ipv6_address = "auto" },
    ]
    cloud_init = {
      dns = { domain = "example.com", servers = ["192.0.2.53"] }
    }
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.clone[0].vm_id == 9000 && proxmox_virtual_environment_vm.this.clone[0].full
    error_message = "Expected a full clone of template 9000."
  }

  assert {
    condition = [for d in proxmox_virtual_environment_vm.this.disk : "${d.interface}:${d.datastore_id}:${d.size}"] == [
      "scsi0:fast:40", "scsi1:fast:100", "scsi2:bulk:200", "sata0:fast:10",
    ]
    error_message = "Data disks must follow the OS disk's bus and datastore unless set."
  }

  assert {
    condition = (
      proxmox_virtual_environment_vm.this.initialization[0].ip_config[0].ipv4[0].address == "192.0.2.10/24" &&
      proxmox_virtual_environment_vm.this.initialization[0].ip_config[0].ipv4[0].gateway == "192.0.2.1" &&
      length(proxmox_virtual_environment_vm.this.initialization[0].ip_config[1].ipv4) == 0 &&
      proxmox_virtual_environment_vm.this.initialization[0].ip_config[1].ipv6[0].address == "auto"
    )
    error_message = "One ip_config per NIC, in order."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].datastore_id == "fast"
    error_message = "The cloud-init drive must default to the OS disk's datastore."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.initialization[0].dns[0].servers == tolist(["192.0.2.53"])
    error_message = "DNS servers must be passed on."
  }

  assert {
    condition     = output.ipv4_address == "192.0.2.10"
    error_message = "ipv4_address must be the static address without prefix."
  }

  assert {
    condition     = proxmox_virtual_environment_file.user_data[0].source_raw[0].file_name == "vm-1234-user-data.yaml"
    error_message = "With vm_id the snippet is named after it."
  }

  assert {
    condition     = yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).fqdn == "web01.example.com"
    error_message = "The FQDN must come from dns.domain."
  }
}

run "generated_user_and_extra_config" {
  command = plan

  variables {
    cloud_init = {
      username            = "ops"
      ssh_authorized_keys = ["ssh-ed25519 AAAA test"]
      packages            = ["qemu-guest-agent", "htop"]
      package_upgrade     = false
      timezone            = "Europe/Berlin"
      runcmd              = ["echo hello"]
    }
    cloud_init_extra_config = {
      write_files = [{ path = "/etc/motd", content = "hi" }]
    }
  }

  assert {
    condition = (
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).users[0].name == "ops" &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).users[0].ssh_authorized_keys == ["ssh-ed25519 AAAA test"] &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).users[0].lock_passwd == true
    )
    error_message = "The user must be created with its keys and a locked password."
  }

  assert {
    condition = (
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).package_upgrade == false &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).timezone == "Europe/Berlin" &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).runcmd == ["systemctl enable --now qemu-guest-agent", "echo hello"] &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).write_files[0].path == "/etc/motd"
    )
    error_message = "Packages, timezone, runcmd and extra config must end up in the cloud-config."
  }
}

run "default_user_keys_and_password" {
  command = plan

  variables {
    cloud_init          = { ssh_authorized_keys = ["ssh-ed25519 AAAA test"] }
    cloud_init_password = "s3cret"
  }

  assert {
    condition = (
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).ssh_authorized_keys == ["ssh-ed25519 AAAA test"] &&
      yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).password == "s3cret" &&
      !can(yamldecode(proxmox_virtual_environment_file.user_data[0].source_raw[0].data).users)
    )
    error_message = "Without a username, keys and password go to the image's default user."
  }
}

run "custom_user_data_and_extra_snippets" {
  command = plan

  variables {
    vm_id = 200
    cloud_init = {
      user_data             = "#cloud-config\nhostname: custom\n"
      vendor_data           = "#cloud-config\npackages: [curl]\n"
      network_data          = "version: 2\n"
      snippets_datastore_id = "snippets"
    }
  }

  assert {
    condition     = proxmox_virtual_environment_file.user_data[0].source_raw[0].data == "#cloud-config\nhostname: custom\n"
    error_message = "Custom user_data must be uploaded unchanged."
  }

  assert {
    condition     = proxmox_virtual_environment_file.user_data[0].datastore_id == "snippets"
    error_message = "Snippets must go to snippets_datastore_id."
  }

  assert {
    condition     = length(proxmox_virtual_environment_file.vendor_data) == 1 && length(proxmox_virtual_environment_file.network_data) == 1 && length(proxmox_virtual_environment_file.meta_data) == 0
    error_message = "Only the given extra snippets are uploaded."
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.initialization[0].ip_config) == 0
    error_message = "network_data replaces ip_config."
  }
}

run "native_user_account_without_snippets" {
  command = plan

  variables {
    cloud_init = {
      use_snippets        = false
      username            = "ops"
      ssh_authorized_keys = ["ssh-ed25519 AAAA test"]
    }
  }

  assert {
    condition     = length(proxmox_virtual_environment_file.user_data) == 0
    error_message = "No snippet is expected with use_snippets = false."
  }

  assert {
    condition = (
      proxmox_virtual_environment_vm.this.initialization[0].user_account[0].username == "ops" &&
      proxmox_virtual_environment_vm.this.initialization[0].user_account[0].keys == tolist(["ssh-ed25519 AAAA test"])
    )
    error_message = "The native user account must be set."
  }

  assert {
    condition     = output.user_data == null && output.user_data_file_id == null
    error_message = "No user-data outputs without snippets."
  }
}

run "no_cloud_init" {
  command = plan

  variables {
    cloud_init = { enabled = false }
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.initialization) == 0 && length(proxmox_virtual_environment_file.user_data) == 0
    error_message = "cloud_init.enabled = false must attach no cloud-init drive and upload nothing."
  }
}

run "uefi" {
  command = plan

  variables {
    bios      = "ovmf"
    machine   = "q35"
    tpm_state = {}
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.efi_disk[0].type == "4m" && proxmox_virtual_environment_vm.this.efi_disk[0].datastore_id == "local-lvm"
    error_message = "bios = ovmf must add a 4m EFI disk on the OS disk's datastore."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.tpm_state[0].version == "v2.0"
    error_message = "tpm_state must default to v2.0."
  }
}

run "rejects_gateway_with_dhcp" {
  command = plan

  variables {
    network_devices = [{ ipv4_gateway = "192.0.2.1" }]
  }

  expect_failures = [var.network_devices]
}

run "rejects_bad_ipv4" {
  command = plan

  variables {
    network_devices = [{ ipv4_address = "192.0.2.10" }]
  }

  expect_failures = [var.network_devices]
}

run "rejects_user_data_without_header" {
  command = plan

  variables {
    cloud_init = { user_data = "hostname: x" }
  }

  expect_failures = [var.cloud_init]
}

run "rejects_snippets_when_disabled" {
  command = plan

  variables {
    cloud_init = { use_snippets = false, vendor_data = "#cloud-config\n" }
  }

  expect_failures = [var.cloud_init]
}

run "rejects_bad_hostpci" {
  command = plan

  variables {
    hostpci = [{ device = "hostpci0" }]
  }

  expect_failures = [var.hostpci]
}
