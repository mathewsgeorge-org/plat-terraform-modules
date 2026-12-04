mock_provider "azapi" {}
mock_provider "random" {}
mock_provider "time" {}

variables {
  application_id                            = "billing"
  environment                               = "test"
  location                                  = "westeurope"
  parent_id                                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming"
  enable_telemetry                          = false
  role_assignment_definition_lookup_enabled = false
}

run "generated_children_and_endpoint_components" {
  command = plan

  variables {
    containers = {
      invoices = {}
      archive  = {}
    }
    queues                             = { work = {} }
    tables                             = { events = {} }
    shares                             = { files = { quota = 10 } }
    storage_data_lake_gen2_filesystems = { lake = {} }
    local_user                         = { reader = {} }
    lock                               = { kind = "CanNotDelete" }
    diagnostic_settings_storage_account = {
      audit = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
    diagnostic_settings_blob = {
      audit = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
    diagnostic_settings_file = {
      audit = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
    diagnostic_settings_queue = {
      audit = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
    diagnostic_settings_table = {
      audit = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs" }
    }
    private_endpoints = {
      blob = {
        subnet_resource_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/network/subnets/private"
        subresource_name              = "blob"
        lock                          = { kind = "CanNotDelete" }
        private_dns_zone_resource_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/network/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"]
        ip_configurations = {
          primary = { private_ip_address = "10.0.0.4" }
        }
      }
      file = {
        subnet_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/network/subnets/private"
        subresource_name   = "file"
      }
    }
  }

  assert {
    condition = (
      output.name == output.generated_names.account &&
      output.containers.invoices.name == output.generated_names["container/invoices"] &&
      output.containers.invoices.name != output.containers.archive.name &&
      output.queues.work.name == output.generated_names["queue/work"] &&
      output.tables.events.name == output.generated_names["table/events"] &&
      output.shares.files.name == output.generated_names["share/files"] &&
      output.data_lake_gen2_filesystems.lake.name == output.generated_names["filesystem/lake"] &&
      module.local_users.reader.name == output.generated_names["local_user/reader"] &&
      module.diagnostic_setting_storage_account.names.audit == output.generated_names["diagnostic/account/audit"] &&
      module.diagnostic_setting_blob.names.audit == output.generated_names["diagnostic/blob/audit"] &&
      module.diagnostic_setting_file.names.audit == output.generated_names["diagnostic/file/audit"] &&
      module.diagnostic_setting_queue.names.audit == output.generated_names["diagnostic/queue/audit"] &&
      module.diagnostic_setting_table.names.audit == output.generated_names["diagnostic/table/audit"] &&
      azapi_resource.lock[0].name == output.generated_names.lock &&
      output.private_endpoints.blob.name != output.private_endpoints.file.name &&
      module.private_endpoints.blob.names.nic == output.generated_names["private_endpoint/blob/nic"] &&
      module.private_endpoints.blob.names.connection == output.generated_names["private_endpoint/blob/connection"] &&
      module.private_endpoints.blob.names.dns == output.generated_names["private_endpoint/blob/dns"] &&
      module.private_endpoints.blob.names["ip/primary"] == output.generated_names["private_endpoint/blob/ip/primary"] &&
      module.private_endpoints.blob.names.lock == output.generated_names["private_endpoint/blob/lock"] &&
      output.generated_names["diagnostic/account/audit"] != output.generated_names["diagnostic/blob/audit"]
    )
    error_message = "Generated names must reach resources, distinguish siblings and include nested endpoint components."
  }
}

run "overrides_and_existing_resource_references_are_preserved" {
  command = plan

  variables {
    name = "stcompatibility001"
    lock = { kind = "CanNotDelete", name = "compat-account-lock" }
    diagnostic_settings_storage_account = {
      audit = {
        name                  = "compat-diagnostics"
        workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/naming/providers/Microsoft.OperationalInsights/workspaces/logs"
      }
    }
    containers = {
      existing = { name = "sftp-data" }
      web      = { name = "$web" }
    }
    local_user = {
      reader = {
        name           = "compatreader"
        home_directory = "sftp-data/incoming"
        permission_scope = [{
          service       = "blob"
          resource_name = "external-container"
          permissions   = { read = true }
        }]
      }
    }
    private_endpoints = {
      blob = {
        name                            = "compat-endpoint"
        network_interface_name          = "compat-nic"
        private_service_connection_name = "compat-connection"
        private_dns_zone_group_name     = "default"
        subnet_resource_id              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/network/providers/Microsoft.Network/virtualNetworks/network/subnets/private"
        subresource_name                = "blob"
        lock                            = { kind = "CanNotDelete", name = "compat-lock" }
        ip_configurations = {
          primary = { name = "compat-ip", private_ip_address = "10.0.0.5" }
        }
      }
    }
  }

  assert {
    condition = (
      output.name == "stcompatibility001" &&
      output.containers.existing.name == "sftp-data" &&
      output.containers.web.name == "$web" &&
      azapi_resource.lock[0].name == "compat-account-lock" &&
      module.diagnostic_setting_storage_account.names.audit == "compat-diagnostics" &&
      module.local_users.reader.home_directory == "sftp-data/incoming" &&
      module.local_users.reader.resource.body.properties.permissionScopes[0].resourceName == "external-container" &&
      output.generated_names["private_endpoint/blob/endpoint"] == "compat-endpoint" &&
      module.private_endpoints.blob.names.nic == "compat-nic" &&
      module.private_endpoints.blob.names.connection == "compat-connection" &&
      output.generated_names["private_endpoint/blob/dns"] == "default" &&
      module.private_endpoints.blob.names["ip/primary"] == "compat-ip" &&
      module.private_endpoints.blob.names.lock == "compat-lock"
    )
    error_message = "Explicit names and arbitrary existing-resource references must remain unchanged."
  }
}
