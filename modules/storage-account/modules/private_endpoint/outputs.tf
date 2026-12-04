output "names" {
  description = "Actual configured endpoint, NIC, connection, optional DNS group, optional lock and IP configuration names. Null means the optional resource/name is not configured."
  value = merge(
    {
      endpoint   = azapi_resource.this.name
      nic        = try(azapi_resource.this.body.properties.customNetworkInterfaceName, null)
      connection = azapi_resource.this.body.properties.privateLinkServiceConnections[0].name
      dns        = try(azapi_resource.private_dns_zone_group[0].name, null)
      lock       = try(azapi_resource.lock[0].name, null)
    },
    {
      for index, key in keys(var.ip_configurations) :
      "ip/${key}" => azapi_resource.this.body.properties.ipConfigurations[index].name
    }
  )
}

output "extended_location" {
  description = "The extended location sent in the private endpoint request as `{ name, type }`, or `null` when the private endpoint is regional. Consumed by the root module's `private_endpoints` output."
  value       = try(azapi_resource.this.body.extendedLocation, null)
}

output "name" {
  description = "The name of the private endpoint."
  value       = azapi_resource.this.name
}

output "private_dns_zone_group_id" {
  description = "The resource ID of the private DNS zone group (if managed by this module), otherwise `null`."
  value       = length(azapi_resource.private_dns_zone_group) > 0 ? azapi_resource.private_dns_zone_group[0].id : null
}

output "resource_id" {
  description = "The resource ID of the private endpoint."
  value       = azapi_resource.this.id
}

output "role_assignments" {
  description = "Map of role assignment resources created at the private endpoint scope, keyed by the input map key."
  value       = module.role_assignments.role_assignments
}
