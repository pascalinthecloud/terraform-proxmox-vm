# Clone a cloud-init ready template (e.g. built with Packer, VM ID 9000), get an
# address via DHCP and log in as "admin" with an SSH key.
module "vm" {
  source = "../.."

  name        = "app01"
  node_name   = "pve01"
  description = "Application server"
  tags        = ["app", "terraform"]

  clone = {
    vm_id = 9000
  }

  cpu    = { cores = 2 }
  memory = { dedicated = 4096 }

  os_disk = {
    datastore_id = "local-lvm"
    size         = 32
  }

  network_devices = [{
    vlan_id = 20
  }]

  cloud_init = {
    username            = "admin"
    ssh_authorized_keys = [var.ssh_public_key]
    timezone            = "Europe/Berlin"
  }
}
