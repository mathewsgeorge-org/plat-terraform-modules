# Ignore Tag Changes example

This example demonstrates how to deploy a resource group with `ignore_tag_changes = true` so tag updates do not trigger infrastructure changes.

Uses platform naming with an isolated random namespace and defaults to `uksouth`.
Do not toggle `ignore_tag_changes` on an existing group without reviewing the
replacement plan: the two settings use distinct upstream resource addresses.
