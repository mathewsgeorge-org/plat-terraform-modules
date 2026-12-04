module "private_endpoints" {
  source   = "./modules/private_endpoint"
  for_each = var.private_endpoints

  location                                  = each.value.location != null ? each.value.location : var.location
  name                                      = module.private_endpoint_naming[each.key].names.endpoint
  parent_id                                 = local.private_endpoint_parent_ids[each.key]
  private_connection_resource_id            = azapi_resource.this.id
  subnet_resource_id                        = each.value.subnet_resource_id
  subresource_name                          = each.value.subresource_name
  application_security_group_resource_ids   = each.value.application_security_group_associations
  dns_zone_group_resource_type              = var.resource_types.private_dns_zone_group
  edge_zone                                 = var.edge_zone
  ip_configurations                         = { for key, config in each.value.ip_configurations : key => merge(config, { name = module.private_endpoint_naming[each.key].names["ip/${key}"] }) }
  lock                                      = each.value.lock == null ? null : merge(each.value.lock, { name = module.private_endpoint_naming[each.key].names.lock })
  lock_resource_type                        = var.resource_types.lock
  manage_dns_zone_group                     = var.private_endpoints_manage_dns_zone_group
  network_interface_name                    = module.private_endpoint_naming[each.key].names.nic
  private_dns_zone_group_name               = module.private_endpoint_naming[each.key].names.dns
  private_dns_zone_resource_ids             = each.value.private_dns_zone_resource_ids
  private_service_connection_name           = module.private_endpoint_naming[each.key].names.connection
  resource_type                             = var.resource_types.private_endpoint
  retry                                     = var.retry
  role_assignment_definition_lookup_enabled = var.role_assignment_definition_lookup_enabled
  role_assignments                          = each.value.role_assignments
  tags                                      = each.value.tags
  timeouts                                  = var.timeouts
}
