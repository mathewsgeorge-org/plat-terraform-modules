# Naming convention, version 1

## Identity and stability

Generated hyphenated names follow:

```text
<type>-<application>-<environment>-<region>-<instance>[-<child>]-<hash8>
```

The readable part is lowercased, punctuation in child discriminators is collapsed
to hyphens, and the readable part is shortened to the resource's length budget.
Tables and local users use the same tokens without separators. Storage accounts
use a compact readable prefix of at most 12 characters plus a 12-character hash,
within the 24-character Azure limit. Readable token boundaries can therefore be
shortened in compact names; the complete identity is always retained in the hash.

The hash is a SHA-256 prefix over a canonical JSON object of application,
environment, canonical location, instance, namespace, lowercased deployment scope,
resource type, lowercased parent identity, and original child discriminator.
Different unmodified child discriminators retain different hashes even when
their readable forms normalize to the same value.

`application_id` allows 1-32 ASCII letters/numbers/hyphens, starting with a
letter. `instance` allows 1-12 ASCII letters/numbers/hyphens, starting with an
alphanumeric, defaulting to `001`. Application and instance case are normalized.
Other unexpected whitespace or unsupported identifier characters are rejected.
The optional namespace allows up to 64 ASCII letters/numbers/periods/underscores/
hyphens and affects the hash only.

Environments: `dev`, `test`, `uat`, `staging`, `prod`.

| Azure location | Stable abbreviation |
| --- | --- |
| westeurope | weu |
| northeurope | neu |
| uksouth | uks |
| ukwest | ukw |
| eastus | eus |
| eastus2 | eu2 |
| westus2 | wu2 |
| westus3 | wu3 |

Pass canonical location identifiers, not display names. Unknown locations fail
validation; add new mappings through a reviewed change without modifying existing
ones. This list is a naming policy, not a guarantee of service availability.

## Exact utility-module examples

For `pay01`, `dev`, `westeurope`, instance `001`, empty namespace and scope
`/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/pay-dev`,
with no parent discriminator:

| Request | Effective name |
| --- | --- |
| virtual_network | `vnet-pay01-dev-weu-001-4c2f10f7` |
| subnet with key `app` | `snet-pay01-dev-weu-001-app-b3719f78` |
| storage_account | `stpay01devweb882247a4c43` |

Resource modules supply parent identities for their children, so those names'
hashes also reflect the owning resource. Use their `generated_names` outputs
rather than reconstructing names.

## Azure rules and exceptions

| Type | Length | Generated alphabet |
| --- | --- | --- |
| Resource group (`rg`) | 1-90 | Lowercase alphanumeric and hyphens |
| VNet | 2-64 | Lowercase alphanumeric and hyphens |
| Subnet, peering, delegation | 1-80 | Lowercase alphanumeric and hyphens |
| Storage account | 3-24 | Lowercase alphanumeric |
| Container, queue, share, filesystem | 3-63 | Lowercase alphanumeric and single hyphens |
| Table | 3-63 | Letters/numbers, starting with a letter |
| Storage local user | 3-64 | Lowercase alphanumeric |
| Private endpoint | 2-64 | Lowercase alphanumeric and hyphens |
| NIC, service connection, DNS zone group, IP configuration | 1-80 | Lowercase alphanumeric and hyphens |
| Diagnostic setting | 1-260 | Lowercase alphanumeric and hyphens |
| Management lock | 1-90 | Lowercase alphanumeric and hyphens |

Overrides are never silently sanitized. They are checked against the resource's
length/character rules, including Azure-permitted resource-group underscores,
parentheses and non-trailing periods, network-name underscores and periods,
table rules, and the special container names `$web`, `$root`, `$logs`.
Azure additionally enforces reserved words and service-specific constraints.

Exact subnet names such as `GatewaySubnet`, `AzureFirewallSubnet`,
`AzureFirewallManagementSubnet` and `AzureBastionSubnet` require explicit
overrides. Azure's fixed storage service/management-policy name `default`, RBAC
GUIDs, existing resource references, service-delegation service names, DNS names,
and API enum values retain their upstream semantics. Naming does not cause
optional resources to be enabled.

References:
[Azure naming rules](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules),
[local user API](https://learn.microsoft.com/rest/api/storagerp/local-users/create-or-update).

## Collisions and replacement

Resource Group derives deployment scope and parent identity from the configured
AzAPI provider's full subscription resource ID (`/subscriptions/<id>`), normalized
to lowercase. Groups have no parent resource group and are unique within their
subscription. Its primary name is always generated, with no `name` input.
Optional lock names include the generated group ID as their parent.
A provider alias selecting another
subscription therefore changes generated group and lock names.

Other resource modules derive deployment scope from the full resource-group ID.
Different instances in the same scope need different `instance` values.
Child map keys are stable logical identities: changing them can change Terraform
addresses and names. Do not use list position when a stable logical key exists.

The utility rejects duplicate effective names per resource type and parent scope
within one request batch, treating containers/filesystems as one namespace and
storage accounts as globally scoped. It cannot detect collisions across module
calls, states or Azure tenants. Eight hash characters provide 32 bits; global
storage hashes provide 48 bits. Neither is a mathematical uniqueness guarantee.

Azure remains authoritative for global availability. If a global name is taken,
the deployment fails explicitly; choose a different stable namespace or instance
and replan. There is no random retry, fallback name or automatic rename.

Changing identity inputs, parent identity, explicit overrides or the convention
can replace resources. Where overrides are supported, existing resources should
keep their explicit names while adopting the library. Resource Group has no
primary-name override; review replacement plans before adopting existing groups.
Convention/hash changes require a breaking library release.
The Resource Group fork retains upstream `ignore_tag_changes` behavior: toggling
it changes resource addresses and can replace the entire group and its contents,
even when the generated name is unchanged.
