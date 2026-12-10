# GitHub Actions validation

## What runs

The root entry workflow, `validate.yml`, handles pull requests, pushes to `main`
and manual dispatch. It selects affected modules and calls
`terraform-validation.yml` separately for each one:

1. Formatting, TFLint and validation of the selected module.
2. Every top-level naming/mock test file and every inherited unit suite.
3. Validation of the retained default examples.
4. For VNet: both existing real-Azure integration suites, including the import and
   external-child preservation scenarios.
5. For Storage: the existing real-Azure integration suite.
6. For Resource Group: the credential-gated real-Azure smoke test of its isolated
   default example, with native Terraform teardown.
7. The selected resource module's default example: saved plan, apply, live resource/name verification,
   unchanged second plan, destroy and verification that its groups are absent.
8. An independent example-recovery job and an aggregate pass/fail result.

### Optional root Terraform deployment template

For repositories that deploy Terraform from the repository root, call the reusable workflow
[`terraform-root-plan-apply.yml`](../.github/workflows/terraform-root-plan-apply.yml).
Its behavior is:

- **Caller PR run:** set `deploy: false` to run `init`, `validate`, `plan`, and
  publish plan output (no apply).
- **Caller manual run (`workflow_dispatch`):** set `deploy: true` to run the same
  steps and then `apply` from the saved `tfplan`.

The template defaults to `working_directory: "."` and can optionally use Azure
OIDC when caller secrets `azure_client_id`, `azure_tenant_id` and
`azure_subscription_id` are passed.

Example caller workflow:

```yaml
name: Terraform deploy

on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
  workflow_dispatch:

jobs:
  terraform:
    uses: mathewsg/plat-terraform-modules/.github/workflows/terraform-root-plan-apply.yml@main
    with:
      working_directory: "."
      terraform_version: "1.17.0"
      deploy: ${{ github.event_name == 'workflow_dispatch' }}
    secrets:
      azure_client_id: ${{ secrets.AZURE_CLIENT_ID }}
      azure_tenant_id: ${{ secrets.AZURE_TENANT_ID }}
      azure_subscription_id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

### Which module pipelines run?

| Changed files | Pipelines |
| --- | --- |
| `modules/virtual-network/**` | Virtual Network only |
| `modules/storage-account/**` | Storage Account only |
| `modules/resource-group/**` | Resource Group only |
| `modules/naming/**` | Naming, Virtual Network, Storage Account and Resource Group |
| `scripts/ci/**`, `tests/**`, `.github/workflows/**` or root `.tf` files | All four |
| Root `.tflint.hcl` | All four |
| An unrecognized module under `modules/**` | All four existing modules; add explicit routing and validation when introducing a new module |
| Documentation only (`.md`, `.markdown` or files under `docs/`) or unrelated files | None |

Documentation files are excluded before applying the module rules. Changes to
multiple resource modules run each affected pipeline. Naming changes run all
three resource pipelines because they depend on naming. Each selected pipeline has its own
checks and, for resource modules, Azure integration, example deployment and
module-scoped recovery jobs. A failing pipeline does not cancel the others.

### Parallel validation stages

Selected modules run in parallel through the parent workflow's module matrix.
Each module also starts these credential-free jobs in parallel:

| Job | Work |
| --- | --- |
| `checks` | Formatting, TFLint and Terraform validation of the module and its default example |
| `mock-tests` | All top-level naming/mock tests; also CI helper tests when the selected module is naming |
| `unit-tests` | Inherited unit suites for Resource Group, Virtual Network and Storage; skipped for naming |

Every job has its own runner, exact-commit checkout, Terraform initialization and
temporary directories. Mock and unit results use separate sanitized artifacts,
`mocked-<module>-root` and `mocked-<module>-unit`, to avoid upload conflicts.

Both Azure suites (integration and example lifecycle) wait for all three jobs
to succeed and still require cloud authorization and protected-environment
approval. They then run in parallel, followed by recovery cleanup. The final
module result checks every applicable job before the parent publishes the single
required status. Naming requires only `checks` and `mock-tests`; no Azure jobs run.

PR selection compares the PR head with its merge base, so unrelated changes
on the target branch do not trigger extra modules. Renames include both the old
and new paths. Pushes compare the previous and current commits. A reviewed
manual PR run uses the same PR selection rules; a manual run without a PR, or
a push without a previous commit, tests all four modules.

Keep the single required `terraform-validation` status. It succeeds only when
all selected pipelines succeed, or reports not applicable when no modules are
selected. Unselected modules do not block the PR. There are no workflow-level
path filters that leave the required status waiting forever.

**Existing Terraform source, examples and test fixtures are not modified by CI.**
No Makefile, substitute drive, global Git change or root examples directory is
required. Ubuntu GitHub-hosted runners use Terraform 1.17.0, TFLint 0.66.0 and PowerShell Core.
Actions are pinned to immutable commits.

All workflow script steps use PowerShell Core. Commit context and status reporting
use GitHub's event JSON, `GITHUB_OUTPUT`, `GITHUB_STEP_SUMMARY` and REST API with the
job token (`GH_TOKEN`); no inline JavaScript or `actions/github-script` remains.
The status-reporting jobs remain checkout-free and keep their existing permissions.

## Simple workflow steps

The reusable workflow runs Terraform and TFLint commands directly:

1. `terraform init`, `terraform fmt -check -recursive`, `tflint --init`,
   `tflint --format=compact` and `terraform validate`.
2. `terraform test` for naming/mock tests.
3. `terraform init -test-directory=tests/unit` and
   `terraform test -test-directory=tests/unit` for resource-module unit tests.
4. `terraform init`, `tflint --format=compact` and `terraform validate` in the default example.
5. After Azure login, `terraform init -test-directory=tests/integration` and
   `terraform test -test-directory=tests/integration`.

### TFLint

TFLint runs in the credential-free `checks` job for every selected module,
alongside the naming/mock and unit-test jobs and before Azure deployment.
The setup action is pinned to an immutable
commit and installs TFLint 0.66.0. Initialization and lint findings fail the job;
there is no `--force` or continue-on-error bypass.

Both commands explicitly use the repository's [`.tflint.hcl`](../.tflint.hcl).
Its bundled Terraform ruleset uses the `recommended` preset. Linting covers the
selected module and its locally referenced child modules, plus a separate check
of the default example. Test fixtures and downloaded dependencies are outside the
lint scope; fixture behavior and migration snapshots remain unchanged. No Azure
credentials or external provider ruleset downloads are required.
Changing the shared configuration selects all four module pipelines.

Scripts are retained for logic that is not a single Terraform command: module
selection, sanitized test reporting, helper tests, the example deployment and
verification lifecycle, and safe recovery. The report helper still rejects
failed suites, missing reports and zero executed tests.

There is **no separate Azure access/preflight job** and no subscription,
container-access or provider-registration probes. Azure login remains necessary
for authentication. Login, Terraform and required cleanup operations report
their own errors. Resource ownership and exact-group deletion safeguards remain
in place; these prevent unsafe cleanup rather than testing access.

## CI scripts explained

The workflows call these PowerShell scripts. Each script has one job:

| Script | Simple explanation | Creates Azure resources? |
| --- | --- | --- |
| [Common.ps1](../scripts/ci/Common.ps1) | Shared functions for module selection, command execution, sanitized test reports, temporary example wrappers and validated cleanup records. Loaded by workflows and other scripts, not run as a separate test. | Not by itself |
| [Resolve-WorkflowContext.ps1](../scripts/ci/Resolve-WorkflowContext.ps1) | Reads the GitHub event, selects the exact checkout/comparison commits and emits cloud/status authorization flags. A manually reviewed PR must remain open at the supplied head SHA. | No |
| [Invoke-Checks.ps1](../scripts/ci/Invoke-Checks.ps1) | Optional local convenience command for formatting, validation, naming/mock and unit tests, and default-example validation. The workflow now runs Terraform directly instead. | No |
| [Invoke-AzureTests.ps1](../scripts/ci/Invoke-AzureTests.ps1) | Optional convenience command for integration tests in the selected Resource Group, VNet or Storage module. The workflow now runs Terraform directly instead. Terraform normally removes the test resources afterwards. | Yes |
| [Invoke-Example.ps1](../scripts/ci/Invoke-Example.ps1) | Deploys the selected default example, checks the deployed names, confirms a second plan has no changes, then destroys the resources and checks they are gone. Records the resource groups before deployment so cleanup can recover them if needed. | Yes |
| [Remove-Examples.ps1](../scripts/ci/Remove-Examples.ps1) | Removes leftover example resource groups listed in validated cleanup records. Runs for one workflow run with an optional module filter, or for expired records whose runs have finished. It does not clean up integration-test resources. | No; deletes recorded example groups |
| [Test-Helpers.ps1](../scripts/ci/Test-Helpers.ps1) | Tests workflow context/trust flags with a fake GitHub API, module selection, sanitized reporting and shared safety checks, including rejecting moved/closed PRs, invalid cleanup records, resource groups in another subscription and example wrappers inside the repository. | No |
| [Test-ExampleLifecycle.ps1](../scripts/ci/Test-ExampleLifecycle.ps1) | Uses fake Terraform and Azure commands to test example deployment and cleanup logic, including failure and unsafe-deployment scenarios. It does not run real Terraform deployments. | No |

### How the workflows use the scripts

- **Commit and trust resolution:** `Resolve-WorkflowContext.ps1` runs before module
  selection. Fork/Dependabot PRs stay credential-free unless explicitly authorized
  by a manual dispatch for the exact reviewed SHA. Environment approval is still
  required for the cloud jobs.
- **Mock/unit and integration tests:** direct Terraform commands, followed
  by `Write-CiTestReport` from `Common.ps1` to publish sanitized results and
  reject empty/failed suites. The naming module's `mock-tests` job also runs both
  `Test-*` scripts.
- **Default example deployments:** `Invoke-Example.ps1 -Module virtual-network`
  or `-Module storage-account` or `-Module resource-group`, in separate jobs from
  the integration tests.
- **Cleanup after testing:** `Remove-Examples.ps1 -RunIdentity "<run-id>-<attempt>" -Module <module> -FailIfRecoveryNeeded`.
  Each pipeline checks only its own module's ledger, so it cannot delete another
  pipeline's active example. If fallback deletion is needed, validation still fails
  so the normal cleanup problem is visible.
- **Scheduled cleanup:** `Remove-Examples.ps1 -Expired`, called by
  [cleanup-examples.yml](../.github/workflows/cleanup-examples.yml) every six
  hours. It considers records that expire 24 hours after they are created.

The parallel check/mock/unit jobs and the Azure integration/example jobs are defined in
[terraform-validation.yml](../.github/workflows/terraform-validation.yml).
Cloud scripts require the Azure configuration described below; do not run them
against a production subscription.

## Important integration-cleanup limitation

The existing integration tests run unchanged using `terraform test`. Terraform
normally tears down their test-managed resources, including after test failures.
The VNet seed/adopt/detach lifecycle remains intact.

**A forced cancellation, runner loss or native teardown failure can leave real
integration-test resources.** Per the approved native-only recovery policy, CI
does not guess their names, scan name prefixes, compare subscription baselines,
or delete those groups with the example janitor. An operator must inspect the
failed run and Azure activity/state before removing integration leftovers.

Default Resource Group, VNet and Storage examples deploy in `uksouth` unless their
`location` input is overridden. They retain random naming for deployment isolation.
The Resource Group smoke test is outside default test discovery; CI runs it only
in the cloud-authorized, protected-environment job with Azure OIDC credentials.
It does not run in credential-free naming or inherited unit jobs.
Both VNet integration fixtures continue to filter recommended, non-EUAP regions
to the shared naming policy's eight approved regions before randomly selecting
one. The import/adopt/detach and parent-update scenarios remain unchanged.
Region availability, policy and quota failures remain failures; CI does not
rewrite fixtures at runtime or retry away those errors.

## Azure and GitHub prerequisites

Configure these outside this repository before enabling cloud validation:

1. A dedicated, non-production Azure test subscription. Never point this workflow
   at production or a subscription containing important shared test resources.
2. An Entra application/service principal with GitHub OIDC federation. No client
   secret is stored by these workflows.
3. `Contributor` on the test subscription, because fixtures create resource
   groups. No role-assignment administration is required by the current suites.
4. Pre-registered `Microsoft.Network` and `Microsoft.Storage` providers. Automatic
   AzureRM provider registration is disabled in CI.
5. A pre-provisioned Azure Storage account and private blob container for example
   state and cleanup ledgers. Disable public blob access. Give the CI identity
   `Storage Blob Data Contributor` on this container. The hosted runner must be
   able to reach the storage endpoint; otherwise use an appropriately isolated
   runner/network design.
6. Subscription policy/quota that permits the regions/resources the unchanged
   examples and fixtures select. Test resources and CI minutes incur cost.

Use the OIDC subject actually emitted by your repository/environment, following
[GitHub's Azure OIDC guidance](https://docs.github.com/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-azure).
Do not blindly copy a subject from another repository; GitHub supports different
subject formats, including immutable repository identifiers.

### GitHub environments

Create two environments:

| Environment | Protection |
| --- | --- |
| `mat-terraform-ci` | Required trusted reviewers; prevent self-approval where available. Approve only the exact reviewed Terraform/workflow/script commit. |
| `terraform-ci-cleanup` | Permit only the default branch. The scheduled janitor needs unattended execution, so do not require manual reviewers here. |

Add a matching Azure federated credential for each environment. Use a separate
cleanup identity if your organization requires a split between deployment and
recovery permissions; it needs the documented test-subscription deletion and
state-container permissions.

Azure tests and immediate cleanup use `mat-terraform-ci`. Configure its variables
and an Azure federated credential matching the actual OIDC subject ending in
`environment:mat-terraform-ci`; a credential for `terraform-ci` will not match.
Scheduled cleanup continues to use the separate `terraform-ci-cleanup` environment.

Set these **environment variables** in both environments:

| Variable | Value |
| --- | --- |
| `AZURE_CLIENT_ID` | Federated service principal client ID |
| `AZURE_TENANT_ID` | Azure tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Dedicated test subscription ID |
| `TFSTATE_STORAGE_ACCOUNT` | Existing private state storage account name |
| `TFSTATE_CONTAINER` | Existing private container name |

These are identifiers, not client secrets. The container/account must exist
before the first run; the workflow deliberately does not bootstrap its own
privileged infrastructure. Configure Azure budgets/alerts and an operator for
native integration-test cleanup failures.

## PR trust model and required status

Configure branch protection/rulesets to require the commit status
**`terraform-validation`**, emitted by GitHub Actions. Restrict its expected
source to GitHub Actions where supported. Do not select only a credential-free
matrix job as the merge gate.

- Same-repository PRs run credential-free checks first. Azure stages then wait
  for approval through `mat-terraform-ci`.
- Fork and Dependabot PRs run credential-free checks but receive no Azure
  credentials automatically. Their relevant runs do not claim full validation.
- The final status is successful only when every required stage and cleanup
  succeeds. Skipped/unauthorized cloud stages do not count as a full pass.
- Do not enable `pull_request_target` for execution of PR Terraform.

To authorize a reviewed fork/bot PR:

1. Review its Terraform, providers, workflows and helper scripts. Azure execution
   is privileged arbitrary code execution, even when a plan looks harmless.
2. Dispatch **Terraform PR validation** from the default branch.
3. Supply `pr_number` and its exact, full reviewed `expected_sha`.
4. Approve the protected cloud environment jobs.

The workflow rejects a moved PR head and checks out the immutable reviewed SHA.
The final trusted reporting job writes the status to that PR commit, not the
default branch. A later PR commit needs a new reviewed run. Fork runs cannot
publish this privileged status themselves. A read-only fork run, even for an
unrelated change, may therefore need this trusted manual dispatch to satisfy the
required status.

Do not manually dispatch a privileged workflow definition from an unreviewed
branch. The cleanup workflow additionally refuses non-default branches.

## How unchanged examples get durable state

CI creates a small Terraform wrapper **only under the runner's temporary
directory**. It calls the existing default example as a child module, disables
its existing telemetry input, and configures an AzureRM backend in the wrapper.
No Terraform file in the checkout is patched or replaced.

Example state keys are isolated by repository, run ID, attempt and module:

```text
<owner>/<repo>/examples/<run-id>-<attempt>/<module>.tfstate
```

Because the examples generate random resource-group names, CI first plans and
applies only the local `random_*` naming helpers. It inspects this targeted plan
and refuses it if any non-random managed resource would change. This narrow
bootstrap makes group names known without creating Azure infrastructure.

The complete saved plan then supplies exact group IDs. CI verifies that each
group is absent, records those exact IDs in a private blob ledger, and only then
applies the Azure plan. If names remain unknown, groups already exist, or
ownership cannot be established, the job fails instead of deploying.

The workflow verifies deployed names against Azure, requires a no-change second
plan, then destroys using the same remote state. Failures are retained even if
fallback cleanup later succeeds.

Resource Group's primary resource is itself an AzAPI resource group, including
either counted tag-management address. Verification uses `az group show` and
the 1-90 character group-name rules. The same subscription checks, exact-group
containment, absent-before-apply proof and ledger safeguards apply; this does not
permit cleanup of pre-existing or unrecorded groups.

## Example recovery and scheduled cleanup

Each resource module's independent cleanup job runs after its Azure jobs,
including failures, and looks only at that module's ledger for the exact
run/attempt. The scheduled janitor remains shared across modules. If fallback deletion was
necessary, it removes the recorded groups but still fails validation so the
normal teardown problem is visible.

`cleanup-examples.yml` runs every six hours and can also be dispatched manually
from the default branch. It processes example ledgers older than 24 hours only
after verifying that their originating GitHub run has completed.

Ledger enumeration requests all matching blobs, not only the default first 5,000.
The unlimited-results option is passed as `--num-results=*` in one native argument
to prevent PowerShell from expanding a standalone wildcard into checkout filenames.

Before any deletion it validates repository, subscription, run identity, module,
state key, source commit, expiry and the pre-deployment absence proof. It deletes
only exact resource-group IDs in a matching ledger and waits for deletion.
Malformed ledgers fail closed. No prefix-wide deletion is performed. Groups
that reappear after a ledger was marked destroyed/recovered are not deleted
automatically, because they may be unrelated replacements.

The janitor **does not recover native integration tests**, and no cleanup can
guarantee completion after a forced runner termination. Keep an operator and
budget alerts in place. Never use a test resource group for unrelated resources:
exact-group recovery deletes the entire group and its contents.

State may remain after fallback recovery and is not reusable for a new run.
Keep old state/ledgers private for investigation. Use a reviewed retention policy
longer than the cleanup window; do not expire pending ledgers before recovery.

## Reports and local validation

Artifacts contain sanitized JSON test names/statuses only, retained for seven
days. Raw JUnit diagnostics, Terraform state and saved plans are not uploaded as
ordinary GitHub artifacts. State and recovery ledgers remain in the private blob
container. Standard Terraform diagnostics appear in job logs.

Credential-free checks can also run locally from PowerShell:

```powershell
$env:RUNNER_TEMP = Join-Path ([System.IO.Path]::GetTempPath()) "avm-local-checks"
.\scripts\ci\Test-Helpers.ps1
.\scripts\ci\Invoke-Checks.ps1 -Module naming
.\scripts\ci\Invoke-Checks.ps1 -Module resource-group
.\scripts\ci\Invoke-Checks.ps1 -Module virtual-network
.\scripts\ci\Invoke-Checks.ps1 -Module storage-account
```

These commands initialize dependencies and write local caches/reports, but do
not deploy Azure resources. Cloud helper scripts require configured Azure
authentication and are not intended to be run casually from a developer checkout.
