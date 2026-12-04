output "names" {
  description = "Effective resource names, indexed by the original naming request keys."
  value       = local.names

  precondition {
    condition     = length(local.invalid_names) == 0
    error_message = "Names violate Azure naming rules for requests: ${join(", ", local.invalid_names)}."
  }

  precondition {
    condition     = length(local.identities) == length(distinct(local.identities))
    error_message = "Two or more resource names collide within the same Azure naming scope. Change the child key, instance or explicit name."
  }
}

output "region_abbreviation" {
  description = "The approved stable abbreviation of the Azure location."
  value       = local.region
}
