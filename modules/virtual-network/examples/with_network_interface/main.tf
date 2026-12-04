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

# Creating a virtual network with a unique name, telemetry settings, and in the specified resource group and location.
module "vnet" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "with_network_interface-vnet-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.0.0.0/16"]
  enable_telemetry = var.enable_telemetry
  subnets = {
    test = {
      address_prefixes = ["10.0.0.0/16"]
    }
  }
}

resource "azurerm_network_interface" "test" {
  location            = azurerm_resource_group.this.location
  name                = module.example_naming.names["network_interface"]
  resource_group_name = azurerm_resource_group.this.name

  ip_configuration {
    name                          = module.example_naming.names["ip_configuration"]
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = module.vnet.subnets["test"].resource_id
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
module "example_naming" {
  source           = "../../../naming"
  application_id   = "example"
  environment      = "dev"
  location         = azurerm_resource_group.this.location
  naming_namespace = "with_network_interface-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    ip_configuration = {
      resource_type = "ip_configuration"
      key           = "ip_configuration"
      parent        = lower(azurerm_resource_group.this.id)
    }
    network_interface = {
      resource_type = "network_interface"
      key           = "network_interface"
      parent        = lower(azurerm_resource_group.this.id)
    }
  }
}