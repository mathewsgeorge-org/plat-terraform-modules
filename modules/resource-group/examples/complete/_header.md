# Complete Resource Group Deployment

This module is used to deploy an Azure Resource Group with all available functionality

Uses platform naming in `uksouth` by default, with a deployment-specific random
namespace, supporting group and managed identity, RBAC and an explicit lock name.
The upstream explicit role-assignment GUIDs and feature configuration are retained.
Enabling `ignore_tag_changes` on an existing group can replace the group; keep
the setting stable after deployment.
