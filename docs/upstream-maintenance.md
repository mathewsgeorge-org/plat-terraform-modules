# Upstream sources and maintenance

These are customized, AVM-derived modules, not newly certified AVM releases.
Preserve each copied `LICENSE`, copyright notice and upstream attribution.
`UPSTREAM.json` records the immutable source; `CUSTOMIZATIONS.md` records changes.

| Local module | Upstream repository | Tag | Commit |
| --- | --- | --- | --- |
| Resource Group | [Source](https://github.com/Azure/terraform-azurerm-avm-res-resources-resourcegroup) | v0.5.0 | `4c7e926d9aa11000d7c31a6b4c26100371b2ac62` |
| Virtual Network | [Source](https://github.com/Azure/terraform-azurerm-avm-res-network-virtualnetwork) | v0.23.0 | `874b2d1ce38cd59ca0759d416cb3e174c2543ffb` |
| Storage Account | [Source](https://github.com/Azure/terraform-azurerm-avm-res-storage-storageaccount) | v0.11.0 | `226f9bbefcc9299ad46f6263fc9005edb39a38e5` |

Copies retain upstream Terraform, nested modules, tests, examples, documentation,
licenses and source provenance. GitHub workflows/actions, agent instructions,
AVM authoring metadata, devcontainer/editor settings and contributor/community
files are intentionally excluded. Repeat this cleanup after upstream updates.
Do not copy upstream release/publishing workflows into the root without review.

The root workflow is intentionally library-focused: no automatic Azure login,
deployments, upstream file synchronization, publishing or commits. The inherited
AVM clean-worktree/commit gates and repository-layout assumptions are not applied
unchanged to this monorepo. Generate inherited READMEs from `_header.md`/`_footer.md`
and the upstream terraform-docs configuration; do not hand-edit generated output.

## Reviewed update process

1. Select an upstream release; record its tag and immutable commit.
2. Compare that release against the recorded upstream baseline, not just against
   the customized source. Review releases, defaults, provider/API changes, moved
   blocks and all newly configurable child names.
3. Apply the upstream delta in an update branch. Keep resource labels and state
   moves intact; reapply the small naming integration where necessary.
4. Update every affected inherited example, fixture and test. Preserve upstream
   feature coverage, plus generated-name and any supported explicit-override coverage.
5. Run formatting, initialization, validation and mocked tests. Run approved
   Azure integration/idempotency tests in an isolated subscription.
6. Inspect plans for unintended renames/replacements. Document migration and
   security/default changes explicitly.
7. Update provenance/customizations and publish a reviewed, tagged library
   release. No unattended merges or floating upstream module versions.

Pinned registry utility dependencies remain dependencies, not local AVM copies.
The library is therefore not an offline dependency bundle. Upgrading a utility
module requires the same naming/behavior compatibility checks.

## Resource Group upgrade checks

The Resource Group fork uses subscription-scoped naming derived from its provider,
not a parent group. Preserve both upstream tag-management resource addresses,
their counts, all migration/removed blocks, RBAC GUID semantics and the original
outputs when upgrading. The primary `name` input is intentionally removed: groups
must use policy-generated names. Remove that argument from callers and review
replacements when adopting an existing group with a different name. Lock-name
overrides remain supported. Toggling `ignore_tag_changes` can replace the group
and its contents.

The inherited unit tests remain, with name-boundary/null cases targeting the
shared utility and generated group/lock expectations in the resource module.
Run the added naming suite and approved integration
smoke test, and review subscription-deployment telemetry permissions. The default
example is isolated by a random namespace and uses `uksouth`; its CI recovery
continues to require exact recorded groups and pre-deployment absence proof.

## App Service: future scope

Inspected on 2026-12-04:

| Resource | Upstream | Release | Commit |
| --- | --- | --- | --- |
| App Service | [web-site](https://github.com/Azure/terraform-azurerm-avm-res-web-site) | v0.25.1 | `318f929cf5f5f402e7c23b368a6787e011f46251` |
| App Service Plan | [web-serverfarm](https://github.com/Azure/terraform-azurerm-avm-res-web-serverfarm) | v2.1.0 | `10e1eeb8182f0dfc0d65131de56a226388eab727` |

The site module requires `service_plan_resource_id`; it does not create its own
plan. A future implementation needs either a separately deployed plan module or
an existing plan ID. Neither App Service module is copied in the initial scope.
