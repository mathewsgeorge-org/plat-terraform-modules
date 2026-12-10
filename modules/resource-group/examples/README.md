# Examples

This directory contains runnable examples for this module:

- [default](default): Deploy a resource group with the minimum required values.
- [complete](complete): Deploy with lock, role assignments, and tags.
- [managed_by](managed_by): Deploy a resource group configured with `managed_by`.
- [ignore_tag_changes](ignore_tag_changes): Deploy with `ignore_tag_changes = true` to ignore tag drift.

All examples use the customized local fork, platform naming and deployment-
isolated random namespaces. Their `location` defaults to `uksouth`. They deploy
real Azure resources and retain the upstream telemetry opt-out input.
Changing generated naming identity or toggling `ignore_tag_changes` can replace
an existing group; review plans before adopting. Resource-group names are always
generated and cannot be overridden.