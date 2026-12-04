terraform {
  required_version = ">= 1.9, < 2.0"

  required_providers {
    # tflint-ignore: terraform_unused_required_providers
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.12"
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



# This is required for resource modules
resource "azurerm_resource_group" "this" {
  location = local.selected_region
  name     = local.supporting_names.resource_group
}

resource "azurerm_virtual_network" "local" {
  location            = azurerm_resource_group.this.location
  name                = module.example_naming.names["virtual_network_1"]
  resource_group_name = azurerm_resource_group.this.name
  address_space       = ["10.0.0.0/16", "10.2.0.0/16"] # Update to ["10.0.0.0/26", "10.2.0.0/16"] to test the resyncing of the remote address space
}

resource "azurerm_virtual_network" "remote" {
  location            = azurerm_resource_group.this.location
  name                = module.example_naming.names["virtual_network_2"]
  resource_group_name = azurerm_resource_group.this.name
  address_space       = ["10.1.0.0/16"]
}

module "peering" {
  source = "../../modules/peering"

  naming_context = {
    application_id   = "example"
    environment      = "dev"
    location         = azurerm_resource_group.this.location
    naming_namespace = "existing_vnet_peering_sync_address_space-${random_string.naming_suffix.result}"
    key              = "peering"
  }
  parent_id                            = azurerm_virtual_network.local.id
  remote_virtual_network_id            = azurerm_virtual_network.remote.id
  allow_forwarded_traffic              = true
  allow_gateway_transit                = true
  allow_virtual_network_access         = true
  create_reverse_peering               = true
  enable_telemetry                     = var.enable_telemetry
  location                             = var.location
  reverse_allow_forwarded_traffic      = false
  reverse_allow_gateway_transit        = false
  reverse_allow_virtual_network_access = true
  reverse_use_remote_gateways          = false
  sync_remote_address_space_enabled    = true
  sync_remote_address_space_triggers = [
    azurerm_virtual_network.local.address_space
  ]
  use_remote_gateways = false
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
module "example_naming" {
  source           = "../../../naming"
  application_id   = "example"
  environment      = "dev"
  location         = azurerm_resource_group.this.location
  naming_namespace = "existing_vnet_peering_sync_address_space-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    virtual_network_1 = {
      resource_type = "virtual_network"
      key           = "virtual_network_1"
      parent        = lower(azurerm_resource_group.this.id)
    }
    virtual_network_2 = {
      resource_type = "virtual_network"
      key           = "virtual_network_2"
      parent        = lower(azurerm_resource_group.this.id)
    }
  }
}