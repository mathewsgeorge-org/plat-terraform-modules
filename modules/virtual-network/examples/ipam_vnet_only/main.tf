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
  location = local.selected_region.name
  name     = local.supporting_names.resource_group
}

data "azurerm_subscription" "this" {}

# Create Network Manager for IPAM
resource "azapi_resource" "network_manager" {
  location  = azurerm_resource_group.this.location
  name      = replace(local.supporting_names.resource_group, "rg", "avnm")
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

# IPAM Pool for VNet address space only
resource "azapi_resource" "ipam_pool" {
  location  = azurerm_resource_group.this.location
  name      = "pool-vnet-only"
  parent_id = azapi_resource.network_manager.id
  type      = "Microsoft.Network/networkManagers/ipamPools@2024-07-01"
  body = {
    properties = {
      addressPrefixes = ["172.16.0.0/12"] # Private range for VNet allocation
      description     = "IPAM Pool for VNet address space allocation only"
      displayName     = "VNet Only Pool"
    }
  }
  retry = {
    interval_seconds     = 10
    max_interval_seconds = 180
    error_message_regex  = ["BadRequest", "Ipam pool.*has Azure resources associated"]
  }
  schema_validation_enabled = false

  depends_on = [azapi_resource.ipam_pool]
}

# Network Security Groups for traditional subnets
resource "azurerm_network_security_group" "web" {
  location            = azurerm_resource_group.this.location
  name                = "${local.supporting_names.network_security_group}-web"
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    access                     = "Allow"
    destination_address_prefix = "*"
    destination_port_range     = "80"
    direction                  = "Inbound"
    name                       = "AllowHTTP"
    priority                   = 1001
    protocol                   = "Tcp"
    source_address_prefix      = "*"
    source_port_range          = "*"
  }
}

resource "azurerm_network_security_group" "app" {
  location            = azurerm_resource_group.this.location
  name                = "${local.supporting_names.network_security_group}-app"
  resource_group_name = azurerm_resource_group.this.name
}

# VNet with IPAM address space allocation but traditional subnet addressing
module "vnet_ipam_traditional_subnets" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "ipam_vnet_only-vnet_ipam_traditional_subnets-${random_string.naming_suffix.result}"

  location  = azurerm_resource_group.this.location
  parent_id = azurerm_resource_group.this.id
  # DNS servers configuration
  dns_servers = {
    dns_servers = toset(["1.1.1.1", "8.8.8.8"])
  }
  enable_telemetry = var.enable_telemetry
  # VNet address space allocated from IPAM pool
  ipam_pools = [{
    id                     = azapi_resource.ipam_pool.id
    number_of_ip_addresses = "65536" # /16 VNet from the /12 pool
  }]
  # Traditional subnets with static addressing (IPAM VNet gets dynamic space)
  subnets = {
    # Static addressing - these addresses will work within common IPAM allocations
    web = {
      address_prefixes = ["172.16.0.0/24"] # First /24 in common /16 IPAM range
      network_security_group = {
        id = azurerm_network_security_group.web.id
      }
      service_endpoints = ["Microsoft.Storage", "Microsoft.Sql"]
    }

    app = {
      address_prefixes = ["172.16.1.0/24"] # Second /24 in common /16 IPAM range
      network_security_group = {
        id = azurerm_network_security_group.app.id
      }
      service_endpoints = ["Microsoft.Storage"]
    }

    data = {
      address_prefixes = ["172.16.2.0/25"] # /25 in common /16 IPAM range
      network_security_group = {
        id = azurerm_network_security_group.app.id
      }
    }

    # Small management subnet at end of range
    management = {
      address_prefixes = ["172.16.255.240/28"] # Small management subnet
      network_security_group = {
        id = azurerm_network_security_group.app.id
      }
    }
  }
  tags = {
    Environment = "test"
    Purpose     = "ipam-vnet-only-demo"
    Scenario    = "ipam-vnet-traditional-subnets"
  }
}

# Demonstrate adding subnet to IPAM VNet using subnet module
module "additional_subnet" {
  source = "../../modules/subnet"

  naming_context = {
    application_id   = "example"
    environment      = "dev"
    location         = azurerm_resource_group.this.location
    naming_namespace = "ipam_vnet_only-${random_string.naming_suffix.result}"
    key              = "additional_subnet"
  }
  parent_id = module.vnet_ipam_traditional_subnets.resource_id
  # Use a specific address prefix within the IPAM-allocated VNet space
  address_prefixes = ["172.16.2.128/27"] # /27 in the expected IPAM range
  enable_telemetry = var.enable_telemetry
  location         = var.location
  network_security_group = {
    id = azurerm_network_security_group.app.id
  }
  service_endpoints = ["Microsoft.KeyVault"]

  depends_on = [module.vnet_ipam_traditional_subnets]
}

resource "random_string" "naming_suffix" {
  length  = 8
  upper   = false
  special = false
}

locals {
  supporting_names = {
    resource_group         = "rg-example-${random_string.naming_suffix.result}"
    network_security_group = "nsg-example-${random_string.naming_suffix.result}"
  }
}