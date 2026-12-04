output "generated_names" {
  description = "Resolved names (including explicit overrides) keyed by virtual_network, subnet/<key>, peering/<key>, reverse_peering/<key>, delegation/<subnet-key>/<index>, diagnostic/<key>, and lock."
  value = merge(
    module.naming.names,
    { for key, name in module.subnet_naming.names : "subnet/${key}" => name },
    module.child_naming.names
  )
}
