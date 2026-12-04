module "naming" {
  source = "../naming"

  application_id   = var.application_id
  environment      = var.environment
  location         = var.location
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = lower(var.parent_id)
  resources = {
    account = {
      resource_type = "storage_account"
      name          = var.name
    }
  }
}

module "child_naming" {
  source = "../naming"

  application_id   = var.application_id
  environment      = var.environment
  location         = var.location
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = lower(var.parent_id)
  resources = merge(
    {
      for child in flatten([
        for kind, children in local.named_children : [
          for key, child in children : {
            id   = "${kind}/${key}"
            kind = kind
            key  = key
            name = child.name
          }
        ]
        ]) : child.id => {
        resource_type = child.kind
        key           = child.key
        parent        = local.naming_account_id
        name          = child.name
      }
    },
    {
      for setting in flatten([
        for service, settings in local.naming_diagnostic_settings : [
          for key, setting in settings : {
            id      = "diagnostic/${service}/${key}"
            service = service
            key     = key
            name    = setting.name
          }
        ]
        ]) : setting.id => {
        resource_type = "diagnostic_setting"
        key           = setting.key
        parent        = local.naming_diagnostic_parent_ids[setting.service]
        name          = setting.name
      }
    },
    var.lock == null ? {} : {
      lock = {
        resource_type = "lock"
        parent        = local.naming_account_id
        name          = var.lock.name
      }
    }
  )
}

module "private_endpoint_naming" {
  source   = "../naming"
  for_each = var.private_endpoints

  application_id   = var.application_id
  environment      = var.environment
  location         = coalesce(each.value.location, var.location)
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = lower(local.private_endpoint_parent_ids[each.key])
  resources = merge(
    {
      endpoint = {
        resource_type = "private_endpoint"
        key           = each.key
        parent        = local.naming_account_id
        name          = each.value.name
      }
      nic = {
        resource_type = "network_interface"
        key           = each.key
        parent        = "${local.naming_account_id}/privateEndpoints/${each.key}"
        name          = each.value.network_interface_name
      }
      connection = {
        resource_type = "service_connection"
        key           = each.key
        parent        = "${local.naming_account_id}/privateEndpoints/${each.key}"
        name          = each.value.private_service_connection_name
      }
      dns = {
        resource_type = "dns_zone_group"
        key           = each.key
        parent        = "${local.naming_account_id}/privateEndpoints/${each.key}"
        name          = each.value.private_dns_zone_group_name
      }
    },
    {
      for key, config in each.value.ip_configurations : "ip/${key}" => {
        resource_type = "ip_configuration"
        key           = key
        parent        = "${local.naming_account_id}/privateEndpoints/${each.key}"
        name          = config.name
      }
    },
    each.value.lock == null ? {} : {
      lock = {
        resource_type = "lock"
        key           = each.key
        parent        = "${local.naming_account_id}/privateEndpoints/${each.key}"
        name          = each.value.lock.name
      }
    }
  )
}
