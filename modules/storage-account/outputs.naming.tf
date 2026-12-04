output "names" {
  description = "Resolved names keyed by stable internal IDs. Children use type/key, diagnostics diagnostic/service/key, and endpoint children private_endpoint/key/component."
  value       = local.resolved_names
}

output "generated_names" {
  description = "Resolved generated or overridden names, using the same stable flat keys as names."
  value       = local.resolved_names
}
