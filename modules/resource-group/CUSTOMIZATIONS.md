# Resource group naming fork

Imported from Azure's `terraform-azurerm-avm-res-resources-resourcegroup` v0.5.0,
commit `4c7e926d9aa11000d7c31a6b4c26100371b2ac62`. See `UPSTREAM.json` and the
retained upstream `LICENSE`. This is a customized local fork, not an unmodified
AVM release or a wrapper around a remote resource-group module.

## Deliberate deviations

- The root requires `application_id`, `environment` and canonical `location`,
  with optional `instance` (default `001`) and `naming_namespace` (default empty).
  The sibling `../naming` utility enforces the shared region/environment policy.
  Its Terraform requirement makes the effective library minimum Terraform 1.10;
  the upstream root provider and Terraform constraints are retained unchanged.
- The upstream `name` input is removed. Resource-group names always use the
  shared `resource_group` / `rg` naming rule, with no caller-supplied override.
  The shared utility continues to enforce Azure's resource-group naming rules.
- The provider's `azapi_client_config.current.subscription_id` supplies the
  lowercased subscription resource ID for naming scope and parent identity.
  No caller-supplied parent resource group or environment subscription is used.
- Optional management locks use policy-generated names scoped to the resolved
  resource-group ID, unless `lock.name` is supplied. Lock creation and kind
  retain their upstream semantics. RBAC assignment names remain GUIDs.
- Resource labels/counts, both tag-management branches, moved/removed blocks,
  original outputs, tags, managed-by, RBAC, retry/timeouts and telemetry remain
  intact. `generated_names` additionally exposes the resolved group/lock names.
  Existing shared naming outputs and hash rules for other types are unchanged.
- All four inherited examples use platform naming inputs and isolated random
  namespaces. Their location is explicit (default `uksouth`), replacing
  upstream random region selection and remote CAF naming. Supporting resource
  groups use the local naming utility; the illustrative managed identity name
  remains outside the naming catalogue.
- The inherited unit suite is retained with naming identity and generated-name
  expectations. Name-boundary and null-override cases target the shared utility
  directly because the resource module no longer accepts `name`. Focused mocked
  naming tests and an opt-in real-Azure smoke test supplement it.

## Adoption and replacement safety

Remove the obsolete `name` argument from callers. Existing groups whose names
differ from the generated policy name can be replaced; this fork provides no
primary-name override for adoption. Explicit lock names remain supported through
`lock.name`. Changing identity, namespace, subscription or a lock override can
replace generated resources. Toggling upstream `ignore_tag_changes` switches
resource addresses and can replace the entire group and its contents; this fork
does not add an automatic state move between those branches. Review the saved
plan and upstream migration guidance before applying.

## Maintenance and validation

Git history, GitHub automation, authoring/agent/editor metadata and community
scaffolding are excluded. Terraform, examples, tests, documentation, metadata,
license and provenance are retained. Do not run automatic AVM synchronization
over this fork; review upgrades against this file and the pinned baseline.

Run root `terraform init -backend=false`, `terraform validate` and
`terraform test`. Initialize and run the inherited suite separately with
`-test-directory=tests/unit`. Integration tests require explicit approved Azure
credentials and use native Terraform teardown; see `tests/README.md`.
Repository CI maintains exact-group ownership ledgers for default examples only.

Regenerate the root README with standalone `terraform-docs -c .terraform-docs.yml .`.
For each example use `terraform-docs -c ..\.terraform-docs.yml .` from its
directory. Headers, footers and upstream terraform-docs configurations are
retained; do not hand-edit generated READMEs or run upstream repository automation.
