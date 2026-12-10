# AVM-derived Terraform module library

Local, customized copies of Azure Verified Modules with shared deterministic
naming. These are **AVM-derived forks**, not unmodified verified releases.
The upstream MIT licenses and Microsoft attribution remain with each copy.

| Module | Upstream release | Documentation |
| --- | --- | --- |
| Resource Group | v0.5.0 | [Module](modules/resource-group/README.md), [customizations](modules/resource-group/CUSTOMIZATIONS.md) |
| Virtual Network | v0.23.0 | [Module](modules/virtual-network/README.md), [customizations](modules/virtual-network/CUSTOMIZATIONS.md) |
| Storage Account | v0.11.0 | [Module](modules/storage-account/README.md), [customizations](modules/storage-account/CUSTOMIZATIONS.md) |
| Shared naming | Local | [Inputs and outputs](modules/naming/README.md), [convention](docs/naming-convention.md) |

Use Terraform >= 1.10, < 2.0. The copied resource modules use **AzAPI**, despite
the upstream repositories' historical `terraform-azurerm-` names. Preserve each
module's provider constraints; configure providers in the calling root.

```hcl
module "resource_group" {
  source = "./modules/resource-group"

  application_id = "pay01"
  environment    = "dev"
  location       = "westeurope"
}

module "network" {
  source = "./modules/virtual-network"

  application_id = "pay01"
  environment    = "dev"
  location       = "westeurope"
  parent_id      = module.resource_group.resource_id
  address_space  = ["10.40.0.0/16"]
  subnets = {
    app = { address_prefixes = ["10.40.1.0/24"] }
  }
}
```

Resource Group names are always generated. Other modules still allow explicit
names for reserved Azure names and existing deployments. Changing application, environment,
location, instance, namespace, parent identity or child key changes generated
names and can force resource replacement. Plan carefully before adopting naming
for an existing deployment.

Resource Group naming derives its scope from the configured provider subscription,
not a parent resource group. It has no `name` input: remove that argument from
callers and review replacements when adopting an existing group with a different
name. Explicit lock names remain supported. Toggling its upstream `ignore_tag_changes`
setting can replace the group and its contents, independently of naming.

Start with the inherited [Resource Group examples](modules/resource-group/examples),
[VNet examples](modules/virtual-network/examples) or
[Storage examples](modules/storage-account/examples). Examples and tests are
maintained within each copied module; there is no repository-root examples folder.

For remote consumption, pin a library Git release and select its subdirectory:

```hcl
source = "git::https://github.com/mathewsg/plat-terraform-modules.git//modules/virtual-network?ref=<published-library-tag>"
```

Replace the placeholder with an actual published library tag. A monorepo is not
automatically a separately published Registry module for each subdirectory.
Pinned upstream utility dependencies still require Registry access.

## Validation

See [GitHub Actions validation](docs/github-actions.md) for the PR pipeline,
OIDC/environment setup, all test tiers, default-example deployment/destruction,
and the native integration-test cleanup limitation.

Use the root Makefile to run checks for one module at a time:

```powershell
make test-naming
make test-virtual-network
make test-storage-account
```

See [testing with Make](docs/testing.md) for prerequisites, inherited unit tests,
default-example validation and troubleshooting. These targets never deploy Azure
resources.

Equivalent direct Terraform commands for the focused suites:

```powershell
terraform -chdir=modules\naming init -backend=false
terraform -chdir=modules\naming test
terraform -chdir=modules\resource-group init -backend=false
terraform -chdir=modules\resource-group validate
terraform -chdir=modules\resource-group test '-filter=tests\naming.tftest.hcl'
terraform -chdir=modules\virtual-network init -backend=false
terraform -chdir=modules\virtual-network validate
terraform -chdir=modules\virtual-network test '-filter=tests\naming.tftest.hcl'
terraform -chdir=modules\storage-account init -backend=false
terraform -chdir=modules\storage-account validate
terraform -chdir=modules\storage-account test '-filter=tests\naming.tftest.hcl'
```

The root validation workflow runs provider-mocked tests and validates inherited
examples, never live deployments. Initialization still downloads dependencies.
Other inherited test suites may deploy real infrastructure: review their test
files and [integration guidance](tests/integration/README.md) before running them.

See [upstream maintenance](docs/upstream-maintenance.md) for provenance, update
policy and App Service planning. The pre-existing root README deletion has been
left untouched; this document is the library entry point instead.
