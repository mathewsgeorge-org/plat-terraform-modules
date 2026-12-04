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

locals {
  address_space = "10.0.0.0/16"
  subnets = {
    for i in range(2) :
    "subnet${i}" => {

      address_prefixes = [cidrsubnet(local.address_space, 8, i)]
    }
  }
}

resource "azurerm_virtual_network" "this" {
  location            = azurerm_resource_group.this.location
  name                = module.example_naming.names["virtual_network"]
  resource_group_name = azurerm_resource_group.this.name
  address_space       = ["10.0.0.0/16"]
}

module "subnets" {
  source = "../../modules/subnet"

  naming_context = {
    application_id   = "example"
    environment      = "dev"
    location         = azurerm_resource_group.this.location
    naming_namespace = "existing_vnet_subnets-${random_string.naming_suffix.result}"
    key              = each.key
  }
  for_each         = local.subnets
  parent_id        = azurerm_virtual_network.this.id
  address_prefixes = each.value.address_prefixes
  enable_telemetry = var.enable_telemetry
  location         = var.location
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
  naming_namespace = "existing_vnet_subnets-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    virtual_network = {
      resource_type = "virtual_network"
      key           = "virtual_network"
      parent        = lower(azurerm_resource_group.this.id)
    }
  }
}