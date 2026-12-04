# Terraform Azure Storage Account Module

This Terraform module is designed to create Azure Storage Accounts and its related resources, including blob containers, queues, tables, and file shares. It also supports the creation of a storage account private endpoint which provides secure and direct connectivity to Azure Storage over a private network.

> [!WARNING]
> Major version Zero (0.y.z) is for initial development. Anything MAY change at any time. A module SHOULD NOT be considered stable till at least it is major version one (1.0.0) or greater. Changes will always be via new versions being published and no changes will be made to existing published versions. For more details please go to <https://semver.org/>

## Features

* Create a storage account with various configuration options such as account kind, tier, replication type, network rules, and identity settings.
* Create blob containers, queues, tables, and file shares within the storage account.
* Support for customer-managed keys for encrypting the data in the storage account.
* Enable private endpoint for the storage account, providing secure access over a private network.

## Limitations

* The storage account name must be globally unique.
* The module creates resources in the same region as the storage account.

> **IMPORTANT** This module manages the Storage Account itself, plus its child containers, queues, tables, file shares, private endpoints and role assignments, through the AzAPI provider, which always authenticates with Microsoft Entra ID and never requires a Storage shared key. We recommend leaving `shared_access_key_enabled = false` (the module default) so that any data-plane access from your own code is also Entra-ID-authenticated. If you also use the [`azurerm` provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs#storage_use_azuread) to manage Storage data-plane resources (for example `azurerm_storage_blob`), set `storage_use_azuread = true` in that provider block. Note that not every Storage service supports Microsoft Entra ID authentication; for those services you will need to enable shared-key access by setting `shared_access_key_enabled = true` on this module.

## Upgrading

### AzAPI provider version

This module requires AzAPI provider version 2.11.0 or later within the 2.x series (`>= 2.11.0, < 3.0.0`). When upgrading to a module release with this requirement, update any AzAPI constraint in your root module that excludes version 2.11.0, then refresh the provider selections recorded in your dependency lock file:

```terraform
terraform {
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.11"
    }
  }
}
```

```shell
terraform init -upgrade
```

### State migration from v0.6.x

Version 0.7.0 moved containers, queues, shares, and tables from resources in the root module to separate child modules. Terraform cannot automatically move an arbitrary `for_each` key from a resource instance to a module instance. Without an explicit state migration, an upgrade can therefore plan to destroy and recreate these resources.

Before applying an upgrade from v0.6.x, add one `moved` block for each existing resource key to the root module that calls this module. For a module call named `storage`, the migrations for keys named `logs`, `jobs`, `content`, and `metadata` are:

```hcl
moved {
  from = module.storage.azapi_resource.containers["logs"]
  to   = module.storage.module.containers["logs"].azapi_resource.this
}

moved {
  from = module.storage.azapi_resource.queue["jobs"]
  to   = module.storage.module.queues["jobs"].azapi_resource.this
}

moved {
  from = module.storage.azapi_resource.share["content"]
  to   = module.storage.module.shares["content"].azapi_resource.this
}

moved {
  from = module.storage.azapi_resource.table["metadata"]
  to   = module.storage.module.tables["metadata"].azapi_resource.this
}
```

The quoted values are the map keys supplied to the module, which can differ from the Azure resource names. Repeat the relevant block for every key. Replace `module.storage` with the actual module address; for example, include an outer `for_each` key as `module.storage["app"]`.

Run `terraform plan` after adding the moves and do not apply if Terraform still proposes replacing these resources. Keep the `moved` blocks in configuration so the migration is applied consistently to every workspace.

> [!WARNING]
> These moves cover only containers, queues, shares, and tables. Review the complete plan for other changes introduced in v0.7.0, including diagnostic settings and role assignments, before applying the upgrade.

If v0.7.x was already applied or an apply failed partway through, first save a backup and inspect the state:

```shell
terraform state pull > terraform-state-backup.json
terraform state list
```

Terraform state can contain sensitive values. Store the backup securely and delete it when it is no longer needed. A resource may already have the correct address, or it may have the incorrect intermediate address produced by v0.7.x:

```text
module.storage.module.containers.azapi_resource.this["logs"]
```

Move an intermediate address to the configured address before applying:

```shell
terraform state mv 'module.storage.module.containers.azapi_resource.this["logs"]' 'module.storage.module.containers["logs"].azapi_resource.this'
```
Use the equivalent `queues`, `shares`, or `tables` address for the other resource types. Do not run a state move when the destination is already present. A state move only updates Terraform's bookkeeping; it cannot restore an Azure resource or its data if the resource was already deleted.

### Unsupported API version during state migration in sovereign clouds

Upgrading from v0.6.x in a sovereign cloud such as US Gov can fail at `terraform plan` with `NoRegisteredProviderFound`, naming an API version that appears nowhere in your configuration:

```text
No registered resource provider found for location 'usgovarizona' and API version
'2026-04-01' for type 'storageAccounts'.
```

The version in that message is not the version this module requests. Version 0.7.0 migrated the storage account from `azurerm_storage_account` to `azapi_resource`, and the module ships a `moved` block for that change. When Terraform applies the move, the AzAPI provider rebuilds the resource state from the ARM resource ID alone. An ARM resource ID does not record an API version, so the provider falls back to the newest version in its own embedded index. The read that follows the move uses that version, and sovereign clouds often lag behind it.

Overriding `resource_types.storage_account` does not help, because the provider cannot see that value while it is migrating state. This is tracked upstream as [Azure/terraform-provider-azapi#1216](https://github.com/Azure/terraform-provider-azapi/issues/1216).

> [!WARNING]
> Do not re-run the plan with `-refresh=false`. The same state move leaves `location` empty, and an empty `location` forces replacement. The read that follows the move is the only step that restores it, so suppressing the refresh turns a blocked plan into one that destroys and recreates the storage account.

To work around this, take the old address out of state and import the account with an explicit API version. Once the source address is gone, the module's `moved` block has nothing left to match and does nothing.

```shell
terraform state pull > terraform-state-backup.json
terraform state rm 'module.storage.azurerm_storage_account.this'
```

Then add an import block to the root module that calls this module, choosing an API version the target cloud supports:

```hcl
import {
  to = module.storage.azapi_resource.this

  identity = {
    id   = "/subscriptions/<subscription-id>/resourceGroups/<resource-group>/providers/Microsoft.Storage/storageAccounts/<account-name>"
    type = "Microsoft.Storage/storageAccounts@2025-08-01"
  }
}
```

Replace `module.storage` with the actual module address. Run `terraform plan` and confirm it does not propose replacing the storage account before you apply. If your state still contains `azurerm_storage_management_policy.this`, it is exposed to the same failure and needs the same treatment.
## Platform naming

This pinned AVM fork uses the local `../naming` module. Supply `application_id`,
`environment`, and an approved `location`; `instance` defaults to `"001"` and
`naming_namespace` defaults to `""`. The uniqueness scope is the lowercase
resource-group `parent_id`. Omit root or configurable child `name` attributes to
generate approved names. Explicit overrides are preserved and validated.

Containers, queues, tables, shares, Data Lake filesystems, local users, diagnostic
settings, account/endpoint locks, private endpoints, NICs, service connections,
DNS zone groups and IP configurations participate. Stable map keys discriminate
children without changing Terraform addresses. Fixed service `default` names and
RBAC GUIDs are unchanged. Existing deployments should explicitly override names to
avoid replacement.

`generated_names` (also available as `names`) exposes all resolved names; existing child outputs also include actual
names. Permission scopes, home directories, lifecycle filters and references to
existing resources are passed through unchanged, never treated as map keys.
For SFTP users targeting a child in this same module, use a matching explicit
container/filesystem/share override, or precompute both references with shared
naming. Do not reference this module's own outputs in its inputs (a Terraform
cycle). Downstream modules may reference `containers[key].name`,
`data_lake_gen2_filesystems[key].name` or `shares[key].name`.

Standalone submodules retain explicit-name compatibility and upstream defaults;
they do not require platform naming context. See [CUSTOMIZATIONS.md](CUSTOMIZATIONS.md)
and [UPSTREAM.json](UPSTREAM.json) for provenance and fork boundaries.

