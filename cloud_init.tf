# Cloud-init snippets, uploaded to the node the VM is created on. The guest
# reads them on its first boot only; the VM ignores initialization changes
# afterwards, so rewriting a snippet for a running VM changes nothing. Their
# content is ignored too, which keeps plans quiet. To rebuild a VM with new
# cloud-init, replace the snippet(s) and the VM in one apply (README,
# "Rebuilding a VM").

resource "proxmox_virtual_environment_file" "user_data" {
  count = local.snippets_enabled ? 1 : 0

  content_type = "snippets"
  datastore_id = local.ci.snippets_datastore_id
  node_name    = var.node_name

  source_raw {
    data      = local.user_data
    file_name = "${local.snippet_prefix}-user-data.yaml"
  }

  lifecycle {
    ignore_changes = [node_name, source_raw]
  }
}

resource "proxmox_virtual_environment_file" "vendor_data" {
  count = local.snippets_enabled && local.ci.vendor_data != null ? 1 : 0

  content_type = "snippets"
  datastore_id = local.ci.snippets_datastore_id
  node_name    = var.node_name

  source_raw {
    data      = local.ci.vendor_data
    file_name = "${local.snippet_prefix}-vendor-data.yaml"
  }

  lifecycle {
    ignore_changes = [node_name, source_raw]
  }
}

resource "proxmox_virtual_environment_file" "meta_data" {
  count = local.snippets_enabled && local.ci.meta_data != null ? 1 : 0

  content_type = "snippets"
  datastore_id = local.ci.snippets_datastore_id
  node_name    = var.node_name

  source_raw {
    data      = local.ci.meta_data
    file_name = "${local.snippet_prefix}-meta-data.yaml"
  }

  lifecycle {
    ignore_changes = [node_name, source_raw]
  }
}

resource "proxmox_virtual_environment_file" "network_data" {
  count = local.snippets_enabled && local.ci.network_data != null ? 1 : 0

  content_type = "snippets"
  datastore_id = local.ci.snippets_datastore_id
  node_name    = var.node_name

  source_raw {
    data      = local.ci.network_data
    file_name = "${local.snippet_prefix}-network-data.yaml"
  }

  lifecycle {
    ignore_changes = [node_name, source_raw]
  }
}
