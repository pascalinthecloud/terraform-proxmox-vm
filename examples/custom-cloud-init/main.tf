# Bring your own cloud-config (here: grow an LVM root after cloning an Ubuntu
# server template) and put the VM on two networks: a VLAN with a static address
# and an untagged storage network without IPv4 but with SLAAC.
module "vm" {
  source = "../.."

  name      = "db01"
  node_name = "pve02"
  vm_id     = 3001
  tags      = ["db", "terraform"]

  clone = {
    vm_id     = 9001
    node_name = "pve01" # template lives on another node
  }

  cpu    = { cores = 4, type = "host" }
  memory = { dedicated = 16384 }

  os_disk = {
    datastore_id = "local-lvm"
    size         = 60
  }

  network_devices = [
    {
      vlan_id      = 30
      ipv4_address = "198.51.100.10/24"
      ipv4_gateway = "198.51.100.1"
    },
    {
      bridge       = "vmbr1"
      mtu          = 9000
      ipv4_address = "none"
      ipv6_address = "auto"
    },
  ]

  cloud_init = {
    dns = {
      servers = ["198.51.100.1", "1.1.1.1"]
    }
    user_data = templatefile("${path.module}/templates/user-data.yaml.tftpl", {
      hostname = "db01"
    })
  }

  startup = {
    order    = 1
    up_delay = 30
  }
  protection = true
}
