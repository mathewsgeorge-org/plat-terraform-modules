# Shared Azure naming

Pure Terraform utility: no providers, Azure access, random state or resources.
Requires Terraform >= 1.10, < 2.0. See [the convention](../../docs/naming-convention.md)
for stability, scope, collision handling and supported region/environment mappings.

```hcl
module "naming" {
  source = "../modules/naming"

  application_id   = "pay01"
  environment      = "dev"
  location         = "westeurope"
  uniqueness_scope = "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/pay-dev"
  resources = {
    network = { resource_type = "virtual_network" }
    app     = { resource_type = "subnet", key = "app", parent = "network" }
    storage = { resource_type = "storage_account" }
  }
}
```

Required inputs: `application_id`, `environment`, canonical `location`,
`uniqueness_scope` and `resources`. Optional `instance` defaults to `"001"` and
`naming_namespace` defaults to `""`. The scope is the full subscription resource
ID (`/subscriptions/<subscription-id>`) for resource groups, otherwise normally
the full resource-group ID. It is case-normalized before hashing.

Each `resources` value has a required `resource_type` and optional `key` (child
discriminator), `parent` (stable parent identity), `name` (unchanged explicit
override), and `scope` (explicit duplicate-detection scope). Use the same parent
identity for siblings. Include a distinct parent for different resource owners.
Map keys identify outputs and are not themselves used as child discriminators.
The `names` output maps the original request keys to validated effective names;
`region_abbreviation` exposes the configured location's abbreviation.

Supported types: `resource_group` (prefix `rg`), `virtual_network`, `subnet`, `peering`, `delegation`,
`storage_account`, `container`, `queue`, `table`, `share`, `filesystem`,
`local_user`, `private_endpoint`, `network_interface`, `service_connection`,
`dns_zone_group`, `ip_configuration`, `diagnostic_setting`, `lock`.

Overrides are validated too. Containers and filesystems share a duplicate-
detection namespace. Storage accounts are checked globally within each request
batch. Azure checks actual name availability across deployments; this module
cannot reserve names or detect resources outside its input map.

RBAC GUIDs, fixed service names, service identifiers and external references are
not human-readable naming requests. Reserved subnet names must be explicit.

Run `terraform init -backend=false` followed by `terraform test` in this directory.
