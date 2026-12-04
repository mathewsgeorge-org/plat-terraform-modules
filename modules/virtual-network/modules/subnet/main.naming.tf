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
      subnet = {
        resource_type = "subnet"
        key           = var.naming_context.key
        parent        = lower(var.parent_id)
        name          = var.name
      }
    },
    { for index, delegation in coalesce(var.delegations, var.delegation, []) : "delegation/${index}" => {
      resource_type = "delegation"
      key           = tostring(index)
      parent        = lower("${var.parent_id}/subnets/${coalesce(var.name, var.naming_context.key)}")
      name          = delegation.name
    } }
  )
}
