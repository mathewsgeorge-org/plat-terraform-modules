locals {
  subnet_name  = var.naming_context == null ? var.name : module.naming[0].names["subnet"]
  ipam_enabled = var.ipam_pools != null
  # Subscription scope used by the interfaces module to resolve role definition
  # names to resource ids. Derived from the virtual network parent_id.
  role_assignment_definition_scope = "/subscriptions/${split("/", var.parent_id)[2]}"
}

locals {
  delegations = var.delegations != null ? [
    for index, delegation in var.delegations : {
      name = var.naming_context == null ? delegation.name : module.naming[0].names["delegation/${index}"]
      properties = {
        serviceName = delegation.service_delegation.name
      }
    }
  ] : local.delegations_legacy
  delegations_legacy = var.delegation != null ? [
    for index, delegation in var.delegation : {
      name = var.naming_context == null ? delegation.name : module.naming[0].names["delegation/${index}"]
      properties = {
        serviceName = delegation.service_delegation.name
      }
    }
  ] : []
}
