locals {
  naming_subscription_id   = lower("/subscriptions/${data.azapi_client_config.current.subscription_id}")
  naming_resource_group_id = lower("${local.naming_subscription_id}/resourceGroups/${module.naming.names.resource_group}")
}
