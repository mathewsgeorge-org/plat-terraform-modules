# Resource groups: customized AVM fork

Local fork of Azure's Resource Group AVM v0.5.0, pinned to commit
`4c7e926d9aa11000d7c31a6b4c26100371b2ac62`. This is not an unmodified verified
release. See [provenance](UPSTREAM.json), [customizations](CUSTOMIZATIONS.md) and
the retained [MIT license](LICENSE).

## Platform naming

Supply `application_id`, `environment` and canonical `location`. Optional
`instance` defaults to `001`; `naming_namespace` defaults to empty. The shared
[naming policy](../../docs/naming-convention.md) generates `rg-...` names using
the configured AzAPI provider's subscription resource ID as scope. No parent
resource group is required. The shared policy enforces approved regions and
environments.

The resource-group name is always generated; this module has no `name` input.
Omit `lock.name` to generate a name for an enabled lock; naming does not enable
locks. Explicit lock names remain supported, and `generated_names` reports
effective names.
The original `name`, `location`, `resource_id` and `resource` outputs are retained.

Removing the `name` input is a breaking interface change: remove that argument
from callers. Existing groups whose names differ from the generated name can be
replaced; there is no legacy group-name override. Changes to naming identity,
namespace, subscription or a lock override can also replace resources.
Toggling `ignore_tag_changes` can replace the entire group and its contents.
Always inspect the plan; this fork does not automatically migrate between the
two tag-management resource addresses.

## Upgrading from 0.4.0

Back up state and inspect the upgrade plan before applying. Keep
`ignore_tag_changes` at its default `false` when upgrading an existing
resource group: setting it to `true` changes the resource address and can
plan to replace the group. Changing this setting later has the same risk.
Review the group, lock, role assignments, and outputs for unintended changes.
The `resource` output has an additional `resource` attribute, so consumers
depending on its exact object shape should review it.

The module now requires AzAPI `~> 2.12`. Telemetry uses subscription-scope
Azure deployments instead of ModTM and, when enabled, requires
`Microsoft.Resources/deployments/read`, `write`, and `delete` permissions at
the subscription scope. Existing telemetry state may require the old
providers for one final initialization before it is forgotten without
destroying it. Set `enable_telemetry = false` to opt out.

Older states still using AzureRM resources require a supported cross-provider
state move to AzAPI and the relevant provider configurations. AzAPI must be
able to derive an Azure resource ID from each source state entry. Inspect the
plan for conversion errors or replacement; if conversion is unsupported,
an explicit state migration or import may be required.

For role assignments created by older AzureRM-based versions, set each
`role_assignments` entry's `name` to its existing assignment GUID before
upgrading. Otherwise, a newly generated name may replace the assignment.
The lock body now includes `notes = null`, where v0.4.0 omitted notes.
Older AzureRM-based versions supplied lock notes. Azure's handling of this
null has not been verified; review existing notes and the upgrade plan.
