output "generated_names" {
  description = "Resolved names (including explicit overrides) keyed by resource_group and, when enabled, lock."
  value       = merge(module.naming.names, module.child_naming.names)
}
