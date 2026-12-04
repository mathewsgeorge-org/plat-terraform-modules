# Opt-in Azure acceptance tests

The default validation workflow uses mocked providers and makes no deployments.
It cannot establish Azure acceptance, service availability, RBAC propagation,
global storage-name availability or absence of replacement on a live state.

The opt-in PowerShell runner initializes, plans, applies and idempotency-checks
one selected inherited example, then attempts destruction even after a partial
apply failure. Examples live only within the copied modules.

```powershell
.\tests\integration\Invoke-Acceptance.ps1 `
  -ExampleDirectory "<path-to-a-copied-module-example>" `
  -ApproveAzureDeployment
```

Authenticate to the isolated subscription before invoking the runner. Supply
`-TerraformVariables @{ key = "value" }` only for inputs declared by the selected
example. Use fresh example working directories/state and unique test identities. Never
point this runner at state containing infrastructure you need to keep: it
deliberately destroys the example's managed resources. Failed cleanup is reported
as an error and requires manual follow-up. The runner is never invoked by CI.

For an authorized acceptance run:

1. Select an isolated subscription and authenticate with least-privilege rights
   sufficient for resource-group creation, networking and storage operations.
2. Select VNet and Storage examples from their copied modules, with distinct
   application/instance identities. Verify generated primary/child names in the plan.
3. Apply representative VNet, Storage and private-endpoint examples.
   Record actual names and check service configuration, endpoint/NIC/connection/
   DNS-group names, child containers/queues/tables/shares and reserved subnet names.
4. Run a second plan with identical inputs and require no changes.
5. Repeat a representative fixture with explicit names to check compatibility.
6. Destroy each deployment with the same inputs and verify resource-group removal.
   Clear any intentionally configured management locks before cleanup.

Inherited AVM integration/E2E suites are retained in each module. Review their
credentials, permissions, regions and costs before selecting an individual test.
Never run all inherited tests blindly: some perform apply operations.

Run cloud tests only with explicit approval. Use short-lived federated CI
credentials if a manual Azure workflow is added; never commit credentials,
state, plan files or service connection secrets.
