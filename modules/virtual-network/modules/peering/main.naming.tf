module "naming" {
  source = "../../../naming"
  count  = var.naming_context == null ? 0 : 1

  application_id   = var.naming_context.application_id
  environment      = var.naming_context.environment
  location         = var.naming_context.location
  instance         = var.naming_context.instance
  naming_namespace = var.naming_context.naming_namespace
  uniqueness_scope = lower(var.parent_id)
  resources = merge(
    {
      peering = {
        resource_type = "peering"
        key           = var.naming_context.key
        parent        = lower("${var.parent_id}|${var.remote_virtual_network_id}")
        scope         = lower(var.parent_id)
        name          = var.name
      }
    },
    var.create_reverse_peering ? {
      reverse = {
        resource_type = "peering"
        key           = var.naming_context.key
        parent        = lower("${var.remote_virtual_network_id}|${var.parent_id}")
        scope         = lower(var.remote_virtual_network_id)
        name          = var.reverse_name
      }
    } : {}
  )
}
