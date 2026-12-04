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

resource "azurerm_route_table" "this" {
  location            = azurerm_resource_group.this.location
  name                = "MyRouteTable"
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_route" "this" {
  address_prefix      = local.address_space
  name                = "acceptanceTestRoute1"
  next_hop_type       = "VnetLocal"
  resource_group_name = azurerm_resource_group.this.name
  route_table_name    = azurerm_route_table.this.name
}

locals {
  address_space = "10.0.0.0/16"
  subnets = {
    for i in range(3) :
    "subnet${i}" => {

      address_prefixes = [cidrsubnet(local.address_space, 8, i)]
      route_table = {
        id = azurerm_route_table.this.id
      }
    }
  }
}

module "vnet" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "new_route-vnet-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.0.0.0/16"]
  enable_telemetry = var.enable_telemetry
  subnets          = local.subnets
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