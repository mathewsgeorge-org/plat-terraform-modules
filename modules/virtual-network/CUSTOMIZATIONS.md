# Virtual network naming fork

Imported from Azure's `terraform-azurerm-avm-res-network-virtualnetwork` v0.23.0,
commit `874b2d1ce38cd59ca0759d416cb3e174c2543ffb`. See `UPSTREAM.json` and the
retained upstream `LICENSE`. This is a customized local fork, not an unmodified
AVM release.

## Deliberate deviations

- The root requires `application_id` and `environment`, with optional `instance`
  (default `001`) and `naming_namespace` (default empty). Location is restricted
  by the shared policy to approved Azure regions.
- The sibling `../naming` utility resolves and validates virtual network,
  subnet, delegation label, forward/reverse peering, diagnostic setting and
  management lock names. Explicit `name`/`reverse_name` overrides are preserved,
  including reserved Azure subnet names. Missing overrides generate names.
- Name generation uses the lower-case resource-group parent scope and resolved
  child parents, stable map keys, and list indices for delegation identity.
  Reverse peerings include both source and destination, in reverse order.
  Delegations under different subnets may legitimately reuse labels.
- Service delegation enum values, external resource IDs, GUID-based role
  assignments, resource/module labels, state moves and original outputs are
  unchanged. `generated_names` additionally exposes resolved names.
- Standalone subnet/peering callers may keep their explicit-name interfaces
  without providing naming identity. They can opt into generation and validation
  with `naming_context`; see the submodule headers for the exact contract.
- Every copied example uses the new API. Example-only supporting resource types
  outside the naming catalogue retain illustrative labels. Examples retain
  random deployment isolation through `naming_namespace`. Region selection is
  constrained to approved regions, including the intersection with IPAM support.
  The upstream examples' existing AzureRM dependencies are retained: this
  naming-only customization does not migrate their providers.
- Existing import/adoption fixtures intentionally preserve explicit resource
  names. Existing mocked tests retain explicit compatibility names and now
  supply naming identity; `tests/naming.tftest.hcl` covers generated integration.
- Both real-Azure integration fixtures randomly select recommended, non-EUAP
  regions filtered to the shared naming policy's eight approved regions, matching
  the examples. Their import/adopt/detach and parent-update lifecycles are
  unchanged. Mocked unit tests cover the region filtering without deploying Azure
  resources.

## Maintenance and validation

Copied GitHub/authoring metadata, workflows and contributor/community scaffolding
are removed; Terraform, examples, tests, module documentation, licenses and
provenance are retained. Repository-root CI is maintained separately. Do not run
automatic AVM file synchronization over this fork. Review upstream upgrades
against this file and the pinned provenance before integrating them.

Run Terraform init/validate and `terraform test -filter=tests/naming.tftest.hcl`
from this directory (quote the selector and use backslashes on Windows).
The inherited unit suite uses `-test-directory=tests/unit` for both init and test.
The integration suites deploy Azure resources and are not part of offline
validation.

Generated README files come from `_header.md`, `_footer.md` and Terraform
sources using the inherited `.terraform-docs.yml` files. Avm.Authoring v0.32.0
rejects this monorepo's ancestor directory named `modules`; standalone
`terraform-docs` is therefore used without running AVM sync or pre-commit.
