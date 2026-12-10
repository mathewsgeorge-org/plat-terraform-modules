output "generated_names" {
  description = "Policy-generated resource_group name and, when enabled, the resolved lock name (including an explicit lock override)."
  value       = merge(module.naming.names, module.child_naming.names)
}
