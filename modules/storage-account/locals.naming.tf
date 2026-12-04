locals {
  naming_account_id = "${lower(var.parent_id)}/providers/Microsoft.Storage/storageAccounts/${module.naming.names.account}"
  named_children = {
    container  = var.containers
    queue      = var.queues
    table      = var.tables
    share      = var.shares
    filesystem = var.storage_data_lake_gen2_filesystems
    local_user = var.local_user
  }
  naming_diagnostic_settings = {
    account = var.diagnostic_settings_storage_account
    blob    = var.diagnostic_settings_blob
    file    = var.diagnostic_settings_file
    queue   = var.diagnostic_settings_queue
    table   = var.diagnostic_settings_table
  }
  naming_diagnostic_parent_ids = {
    account = local.naming_account_id
    blob    = "${local.naming_account_id}/blobServices/default"
    file    = "${local.naming_account_id}/fileServices/default"
    queue   = "${local.naming_account_id}/queueServices/default"
    table   = "${local.naming_account_id}/tableServices/default"
  }
  named_diagnostic_settings = {
    for service, settings in local.naming_diagnostic_settings : service => {
      for key, setting in settings : key => merge(setting, {
        name = module.child_naming.names["diagnostic/${service}/${key}"]
      })
    }
  }
  private_endpoint_parent_ids = {
    for key, endpoint in var.private_endpoints : key => (
      endpoint.resource_group_name == null ? var.parent_id :
      "/subscriptions/${regex("^/subscriptions/([^/]+)/", var.parent_id)[0]}/resourceGroups/${endpoint.resource_group_name}"
    )
  }
  resolved_names = merge(
    module.naming.names,
    module.child_naming.names,
    merge([for key, naming in module.private_endpoint_naming : {
      for component, name in naming.names : "private_endpoint/${key}/${component}" => name
    }]...)
  )
}
