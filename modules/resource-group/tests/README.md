# Tests

## Credential-free suites

From the repository root:

```powershell
terraform -chdir=modules\resource-group init -backend=false
terraform -chdir=modules\resource-group validate
terraform -chdir=modules\resource-group test
terraform -chdir=modules\resource-group init -backend=false '-test-directory=tests\unit'
terraform -chdir=modules\resource-group test '-test-directory=tests\unit'
```

The top-level naming suite mocks AzAPI and random providers. It covers generated
group/lock names, explicit lock overrides, provider subscription scope and case
normalization, optional locks, and both upstream tag-management addresses.
The inherited unit suite retains name, lock, role-assignment and tag-mode
coverage. Name-boundary and null-override cases exercise the shared naming
utility directly; the resource module has no primary `name` input.

## Real-Azure smoke test: explicit credentials and approval required

The integration directory is not discovered by the default `terraform test`.
CI runs it only after credential-free checks pass, cloud execution is authorized,
and the protected Azure environment is approved. That job supplies the isolated
subscription's OIDC credentials. Do not run these commands against production
or merely because Azure CLI happens to have a cached login.

After approval and explicit configuration of the intended test subscription
and Azure credentials:

```powershell
.\scripts\ci\Invoke-AzureTests.ps1 -Module resource-group
```

The equivalent direct commands are:

```powershell
terraform -chdir=modules\resource-group init -backend=false '-test-directory=tests\integration'
terraform -chdir=modules\resource-group test '-test-directory=tests\integration'
```

The smoke test applies the retained default example in `uksouth`, disables
telemetry and uses a random naming namespace. It checks generated names, the
live group ID and original outputs. Terraform performs native teardown.
Runner loss or teardown failure can leave real resources requiring manual
inspection and cleanup; native test resources are not in the example janitor's
ownership ledger.

The separate CI default-example lifecycle verifies names against Azure, requires
a no-change second plan, destroys resources and checks group absence. Its exact
group ledger and recovery safeguards also support the Resource Group module.
