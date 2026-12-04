module "naming" {
  source = "../naming"

  application_id   = var.application_id
  environment      = var.environment
  location         = var.location
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = lower(var.parent_id)
  resources = {
    virtual_network = {
      resource_type = "virtual_network"
      parent        = lower(var.parent_id)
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
    { for key, peering in var.peerings : "peering/${key}" => {
      resource_type = "peering"
      key           = key
      parent        = lower("${local.virtual_network_id}|${peering.remote_virtual_network_resource_id}")
      scope         = lower(local.virtual_network_id)
      name          = peering.name
    } },
    { for key, peering in var.peerings : "reverse_peering/${key}" => {
      resource_type = "peering"
      key           = key
      parent        = lower("${peering.remote_virtual_network_resource_id}|${local.virtual_network_id}")
      scope         = lower(peering.remote_virtual_network_resource_id)
      name          = peering.reverse_name
    } if peering.create_reverse_peering },
    { for key, diagnostic in var.diagnostic_settings : "diagnostic/${key}" => {
      resource_type = "diagnostic_setting"
      key           = key
      parent        = lower(local.virtual_network_id)
      name          = diagnostic.name
    } },
    var.lock == null ? {} : {
      lock = {
        resource_type = "lock"
        parent        = lower(local.virtual_network_id)
        name          = var.lock.name
      }
    },
    merge({}, [for key, subnet in var.subnets : {
      for index, delegation in coalesce(subnet.delegations, []) : "delegation/${key}/${index}" => {
        resource_type = "delegation"
        key           = tostring(index)
        parent        = lower("${local.virtual_network_id}/subnets/${module.subnet_naming.names[key]}")
        name          = delegation.name
      }
    }]...)
  )
}

# Delegation names use the resolved subnet as their parent, independently of
# the collection that resolves delegation labels.
module "subnet_naming" {
  source = "../naming"

  application_id   = var.application_id
  environment      = var.environment
  location         = var.location
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = lower(var.parent_id)
  resources = { for key, subnet in var.subnets : key => {
    resource_type = "subnet"
    key           = key
    parent        = lower(local.virtual_network_id)
    name          = subnet.name
  } }
}
