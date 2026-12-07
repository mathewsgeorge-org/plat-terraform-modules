# Storage account fork

Imported from the exact upstream version and commit in `UPSTREAM.json`; the MIT
license and upstream attribution are retained. This is a platform fork, not an
unmodified AVM release.

- Root naming is composed with `../naming`. Application, environment and supported
  region context is mandatory even when explicitly overriding resource names.
- Account and configurable child names default to the platform convention.
  Collection keys remain stable Terraform instance keys and become child
  discriminators. Explicit names are preserved and validated by shared naming.
- Private endpoints include generated NIC, connection, DNS group, IP configuration
  and lock names. The root DNS group default is generated rather than `default`.
- Fixed service names, protocol enums, reference strings, management-policy rules
  and upstream RBAC GUID generation are unchanged.
- Standalone submodules retain their upstream explicit-name interfaces and
  defaults; naming is applied by the root composition, not forced on standalone
  callers.
- Generated names can rename existing resources. Preserve deployed names with
  overrides before adopting this fork. Existing labels, state moves and outputs
  remain intact; `names` is an additional output.
- The default example uses `location`, defaulting to `uksouth` for testing.
  Random naming retains deployment isolation; the shared naming region policy
  still applies when overriding the location.
- Local-user home directories and permission resource names, lifecycle prefix
  filters, and external resource strings are never silently translated from map
  keys. Use matching explicit overrides for same-module references, or calculate
  names with the shared naming module before supplying both values. Other modules
  can consume the resolved container/filesystem/share outputs.
- Copied upstream workflows remain nested and inactive. Do not copy them into the
  repository root. Do not run automatic upstream file synchronization or
  `avm pre-commit` against this fork; those operations can overwrite customizations.
  Parent-repository CI and tooling govern the fork.
