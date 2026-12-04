terraform {
  required_version = ">= 1.9, < 2.0"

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



# This is required for resource modules
resource "azurerm_resource_group" "this" {
  location = local.selected_region
  name     = local.supporting_names.resource_group
}

#Defining the first virtual network (vnet-1) with its subnets and settings.
module "vnet1" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "peer_only_specified_subnets-vnet1-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.0.0.0/16", "10.1.0.0/16"]
  enable_telemetry = var.enable_telemetry
  subnets = {
    subnet1 = {
      address_prefixes = ["10.0.1.0/24", "10.0.2.0/24"]
    }
    subnet2 = {
      address_prefixes = ["10.0.3.0/24", "10.0.4.0/24"]
    }
    subnet3 = {
      address_prefixes = ["10.0.5.0/24", "10.0.6.0/24"]
    }
  }
}

module "vnet2" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "peer_only_specified_subnets-vnet2-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.2.0.0/16", "10.3.0.0/16"]
  enable_telemetry = var.enable_telemetry
  peerings = {
    peertovnet1 = {
      remote_virtual_network_resource_id = module.vnet1.resource_id
      allow_forwarded_traffic            = true
      allow_gateway_transit              = true
      allow_virtual_network_access       = true
      peer_complete_vnets                = false
      local_peered_subnets = [
        {
          subnet_name = module.local_subnet_names.names["subnet1"]
        },
        {
          subnet_name = module.local_subnet_names.names["subnet2"]
        }
      ]
      remote_peered_subnets = [
        {
          subnet_name = module.vnet1.subnets["subnet1"].name # NOTE: We are building an implicit dependency here as we need the peering to be destroyed prior to the subnet
        },
        {
          subnet_name = module.vnet1.subnets["subnet2"].name
        }
      ]

      create_reverse_peering               = true
      reverse_allow_forwarded_traffic      = false
      reverse_allow_gateway_transit        = false
      reverse_allow_virtual_network_access = true
      reverse_peer_complete_vnets          = false
      reverse_local_peered_subnets = [
        {
          subnet_name = module.vnet1.subnets["subnet1"].name
        },
        {
          subnet_name = module.vnet1.subnets["subnet2"].name
        }
      ]
      reverse_remote_peered_subnets = [
        {
          subnet_name = module.local_subnet_names.names["subnet1"]
        },
        {
          subnet_name = module.local_subnet_names.names["subnet2"]
        }
      ]
    }
  }
  subnets = {
    subnet1 = {
      address_prefixes = ["10.2.1.0/24", "10.2.2.0/24"]
    }
    subnet2 = {
      address_prefixes = ["10.2.3.0/24", "10.2.4.0/24"]
    }
    subnet3 = {
      address_prefixes = ["10.2.5.0/24", "10.2.6.0/24"]
    }
  }

  depends_on = [
    azapi_update_resource.allow_multiple_peering_links_between_vnets
  ]
}

module "local_subnet_names" {
  source           = "../../../naming"
  application_id   = "example"
  environment      = "dev"
  location         = azurerm_resource_group.this.location
  naming_namespace = "peer_only_specified_subnets-vnet2-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    for key in ["subnet1", "subnet2"] : key => {
      resource_type = "subnet"
      key           = key
      parent        = lower("${azurerm_resource_group.this.id}/providers/Microsoft.Network/virtualNetworks/${module.local_vnet_name.names["vnet"]}")
    }
  }
}

module "local_vnet_name" {
  source           = "../../../naming"
  application_id   = "example"
  environment      = "dev"
  location         = azurerm_resource_group.this.location
  naming_namespace = "peer_only_specified_subnets-vnet2-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    vnet = {
      resource_type = "virtual_network"
      parent        = lower(azurerm_resource_group.this.id)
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