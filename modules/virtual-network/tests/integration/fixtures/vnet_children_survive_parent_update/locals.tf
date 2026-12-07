locals {
  approved_regions = [for region in module.regions.regions : region if contains(["westeurope", "northeurope", "uksouth", "ukwest", "eastus", "eastus2", "westus2", "westus3"], region.name)]
  selected_region  = local.approved_regions[random_integer.region_index.result].name
}
