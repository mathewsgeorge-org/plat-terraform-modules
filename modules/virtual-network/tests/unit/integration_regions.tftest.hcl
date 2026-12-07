mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_id          = "00000000-0000-0000-0000-000000000000"
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "random" {}

override_module {
  target = module.regions
  outputs = {
    regions = [
      { name = "japanwest" },
      { name = "westeurope" },
      { name = "germanywestcentral" },
      { name = "eastus" },
      { name = "eastus2euap" },
    ]
  }
}

override_resource {
  target          = random_integer.region_index
  override_during = plan
  values = {
    result = 1
  }
}

override_resource {
  target          = azapi_resource.resource_group
  override_during = plan
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/integration-regions"
  }
}

run "import_seed_selects_only_approved_regions" {
  command = plan

  module {
    source = "./tests/integration/fixtures/imported_vnet_seed"
  }

  assert {
    condition = (
      toset([for region in local.approved_regions : region.name]) == toset(["westeurope", "eastus"]) &&
      random_integer.region_index.min == 0 &&
      random_integer.region_index.max == 1 &&
      azapi_resource.resource_group.location == "eastus"
    )
    error_message = "The import seed must exclude unsupported/canary regions and sample only the filtered approved list."
  }
}

run "parent_update_selects_only_approved_regions" {
  command = plan

  module {
    source = "./tests/integration/fixtures/vnet_children_survive_parent_update"
  }

  variables {
    address_space = ["10.60.0.0/16"]
  }

  assert {
    condition = (
      toset([for region in local.approved_regions : region.name]) == toset(["westeurope", "eastus"]) &&
      random_integer.region_index.min == 0 &&
      random_integer.region_index.max == 1 &&
      azapi_resource.resource_group.location == "eastus" &&
      module.vnet.resource.location == "eastus"
    )
    error_message = "The parent-update fixture must sample only approved regions and pass the selected region to the VNet module."
  }
}
