# Upgrading from the homelab-infrastructure module this one grew out of
# (terraform/modules/proxmox): its user-data snippet had no count.
moved {
  from = proxmox_virtual_environment_file.user_data_cloud_config
  to   = proxmox_virtual_environment_file.user_data[0]
}
