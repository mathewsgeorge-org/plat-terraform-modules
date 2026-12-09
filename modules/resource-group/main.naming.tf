module "naming" {
  source = "../naming"

  application_id   = var.application_id
  environment      = var.environment
  location         = var.location
  instance         = var.instance
  naming_namespace = var.naming_namespace
  uniqueness_scope = local.naming_subscription_id
  resources = {
    resource_group = {
      resource_type = "resource_group"
      parent        = local.naming_subscription_id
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
  uniqueness_scope = local.naming_subscription_id
  resources = var.lock == null ? {} : {
    lock = {
      resource_type = "lock"
      parent        = local.naming_resource_group_id
      name          = var.lock.name
    }
  }
}
