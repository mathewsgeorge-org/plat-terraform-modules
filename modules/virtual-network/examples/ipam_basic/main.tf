terraform {
  required_version = ">= 1.9.2"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.11"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}



resource "azurerm_resource_group" "this" {
  location = local.selected_region
  name     = "${local.supporting_names.resource_group}-retry-test"
}

data "azurerm_subscription" "this" {}

# Create Network Manager and IPAM Pool
resource "azapi_resource" "network_manager" {
  location  = azurerm_resource_group.this.location
  name      = replace(azurerm_resource_group.this.name, "rg-", "avnm-")
  parent_id = azurerm_resource_group.this.id
  type      = "Microsoft.Network/networkManagers@2024-07-01"
  body = {
    properties = {
      networkManagerScopeAccesses = []
      networkManagerScopes = {
        subscriptions = [data.azurerm_subscription.this.id]
      }
    }
  }
  retry = {
    interval_seconds     = 10
    max_interval_seconds = 180
    error_message_regex  = ["CannotDeleteResource", "Cannot delete resource while nested resources exist"]
  }
  schema_validation_enabled = false
}

resource "azapi_resource" "ipam_pool" {
  location  = azurerm_resource_group.this.location
  name      = "pool-retry-test"
  parent_id = azapi_resource.network_manager.id
  type      = "Microsoft.Network/networkManagers/ipamPools@2024-07-01"
  body = {
    properties = {
      addressPrefixes = ["10.0.0.0/16"]
      description     = "IPAM Pool for testing retry logic with multiple simultaneous subnet allocations"
      displayName     = "Retry Test Pool"
    }
  }
  retry = {
    interval_seconds     = 10
    max_interval_seconds = 180
    error_message_regex  = ["BadRequest", "Ipam pool.*has Azure resources associated"]
  }
  schema_validation_enabled = false

  depends_on = [azapi_resource.network_manager]
}

# TEST: Multiple IPAM subnets created simultaneously (no time delays)
# This should trigger the error we want to capture and handle with retry logic
module "vnet_retry_test" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "ipam_basic-vnet_retry_test-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  enable_telemetry = var.enable_telemetry
  # VNet gets address space from IPAM pool
  ipam_pools = [{
    id                     = azapi_resource.ipam_pool.id
    number_of_ip_addresses = "256"
  }]
  # Multiple IPAM subnets - this should test the retry logic
  subnets = {
    # All these will try to allocate simultaneously
    subnet1 = {
      ipam_pools = [{
        pool_id                = azapi_resource.ipam_pool.id
        number_of_ip_addresses = "64"
      }]
    }
    subnet2 = {
      ipam_pools = [{
        pool_id                = azapi_resource.ipam_pool.id
        number_of_ip_addresses = "64"
      }]
    }
    subnet3 = {
      ipam_pools = [{
        pool_id                = azapi_resource.ipam_pool.id
        number_of_ip_addresses = "32"
      }]
    }
    subnet4 = {
      ipam_pools = [{
        pool_id                = azapi_resource.ipam_pool.id
        number_of_ip_addresses = "32"
      }]
    }
  }
}

resource "random_string" "naming_suffix" {
  length  = 8
  upper   = false
  special = false
}

locals {
  supporting_names = {
    resource_group = "rg-example-${random_string.naming_suffix.result}"
  }
}