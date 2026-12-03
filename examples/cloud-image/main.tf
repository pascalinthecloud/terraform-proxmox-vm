# No template needed: download the Ubuntu cloud image once and import it as the
# boot disk. Static address, serial console, UEFI.
resource "proxmox_virtual_environment_download_file" "ubuntu" {
  content_type = "import"
  datastore_id = "local"
  node_name    = "pve01"
  url          = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
  file_name    = "noble-server-cloudimg-amd64.qcow2"
}

module "vm" {
  source = "../.."

  name      = "web01"
  node_name = "pve01"
  vm_id     = 2001
  tags      = ["terraform", "web"]

  bios          = "ovmf"
  machine       = "q35"
  scsi_hardware = "virtio-scsi-single"

  cpu    = { cores = 4 }
  memory = { dedicated = 8192 }

  os_disk = {
    interface   = "scsi0"
    size        = 20
    import_from = proxmox_virtual_environment_download_file.ubuntu.id
    ssd         = true
  }

  data_disks = [
    { size = 100 }, # scsi1, /dev/sdb
  ]

  # Ubuntu cloud images log to the serial console.
  serial_devices = [{}]
  vga            = { type = "serial0" }

  network_devices = [{
    ipv4_address = "192.0.2.21/24"
    ipv4_gateway = "192.0.2.1"
  }]

  cloud_init = {
    dns = {
      domain  = "example.com"
      servers = ["192.0.2.1"]
    }
    # Keys for the image's default user ("ubuntu").
    ssh_authorized_keys = [var.ssh_public_key]
    packages            = ["qemu-guest-agent", "nginx"]
  }

  # Merged into the generated cloud-config.
  cloud_init_extra_config = {
    write_files = [{
      path    = "/var/www/html/index.html"
      content = "<h1>web01</h1>\n"
    }]
  }
}
