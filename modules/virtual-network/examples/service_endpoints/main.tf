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

## Section to provide a random suffix for the resource names
# This allows us to randomize the names of the resources
resource "random_string" "this" {
  length  = 6
  numeric = true
  special = false
  upper   = false
}

## Section to create a resource group for the virtual network
# This creates a resource group in the specified location
resource "azurerm_resource_group" "this" {
  location = local.selected_region.name
  name     = local.supporting_names.resource_group
}

# This is the module call
# Do not specify location here as the PIN data will be used to determine the deployment region
module "virtualnetwork" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "service_endpoints-virtualnetwork-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.0.0.0/16"]
  enable_telemetry = var.enable_telemetry
  subnets = {
    # Subnet with service endpoints
    subnet_all_endpoints = {
      address_prefix = "10.0.0.0/24"
      service_endpoints = [
        "Microsoft.Storage",
        "Microsoft.Sql",
        "Microsoft.AzureCosmosDB",
        "Microsoft.KeyVault",
        "Microsoft.ServiceBus",
        "Microsoft.EventHub",
        "Microsoft.Web",
        "Microsoft.CognitiveServices",
        # Container registry is in preview and not available in all regions
        # "Microsoft.ContainerRegistry",
      ]
    }
    subnet_storage_global = {
      address_prefix    = "10.0.1.0/24"
      service_endpoints = ["Microsoft.Storage.Global"]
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