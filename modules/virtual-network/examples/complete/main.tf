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
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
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
  storage_use_azuread = true
}



# This is required for resource modules
resource "azurerm_resource_group" "this" {
  location = local.selected_region
  name     = local.supporting_names.resource_group
}

#Creating a Route Table with a unique name in the specified location.
resource "azurerm_route_table" "this" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.route_table
  resource_group_name = azurerm_resource_group.this.name
}

# Creating a DDoS Protection Plan in the specified location.
resource "azurerm_network_ddos_protection_plan" "this" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.network_ddos_protection_plan
  resource_group_name = azurerm_resource_group.this.name
}

# Creating a NAT Gateway in the specified location.
resource "azurerm_nat_gateway" "this" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.nat_gateway
  resource_group_name = azurerm_resource_group.this.name
}

# Fetching the public IP address of the Terraform executor used for NSG
data "http" "public_ip" {
  method = "GET"
  url    = "http://api.ipify.org?format=json"
}

resource "azurerm_network_security_group" "https" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.network_security_group
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    access                     = "Allow"
    destination_address_prefix = "*"
    destination_port_range     = "443"
    direction                  = "Inbound"
    name                       = "AllowInboundHTTPS"
    priority                   = 100
    protocol                   = "Tcp"
    source_address_prefix      = jsondecode(data.http.public_ip.response_body).ip
    source_port_range          = "*"
  }
}

resource "azurerm_user_assigned_identity" "this" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.user_assigned_identity
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_storage_account" "this" {
  account_replication_type        = "ZRS"
  account_tier                    = "Standard"
  location                        = azurerm_resource_group.this.location
  name                            = module.example_naming.names["storage_account"]
  resource_group_name             = azurerm_resource_group.this.name
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
}

resource "azurerm_subnet_service_endpoint_storage_policy" "this" {
  location            = azurerm_resource_group.this.location
  name                = "sep-${random_string.naming_suffix.result}"
  resource_group_name = azurerm_resource_group.this.name

  definition {
    name = "name1"
    service_resources = [
      azurerm_resource_group.this.id,
      azurerm_storage_account.this.id
    ]
    description = "definition1"
    service     = "Microsoft.Storage"
  }
}

resource "azurerm_log_analytics_workspace" "this" {
  location            = azurerm_resource_group.this.location
  name                = local.supporting_names.log_analytics_workspace
  resource_group_name = azurerm_resource_group.this.name
}

#Defining the first virtual network (vnet-1) with its subnets and settings.
module "vnet1" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "complete-vnet1-${random_string.naming_suffix.result}"

  location      = azurerm_resource_group.this.location
  parent_id     = azurerm_resource_group.this.id
  address_space = var.address_space_vnet1
  ddos_protection_plan = {
    id = azurerm_network_ddos_protection_plan.this.id
    # due to resource cost
    enable = false
  }
  diagnostic_settings = {
    sendToLogAnalytics = {
      workspace_resource_id          = azurerm_log_analytics_workspace.this.id
      log_analytics_destination_type = "Dedicated"
    }
  }
  dns_servers = {
    dns_servers = ["8.8.8.8", "1.1.1.1", "1.0.0.1"]
  }
  enable_telemetry     = var.enable_telemetry
  enable_vm_protection = true
  encryption = {
    enabled = true
    #enforcement = "DropUnencrypted"  # NOTE: This preview feature requires approval, leaving off in example: Microsoft.Network/AllowDropUnecryptedVnet
    enforcement = "AllowUnencrypted"
  }
  flow_timeout_in_minutes = 30
  role_assignments = {
    role1 = {
      principal_id               = azurerm_user_assigned_identity.this.principal_id
      role_definition_id_or_name = "Contributor"
    }
  }
  subnets = {
    subnet0 = {
      default_outbound_access_enabled = false
      #sharing_scope                   = "Tenant"  #NOTE: This preview feature requires approval, leaving off in example: Microsoft.Network/EnableSharedVNet
      address_prefixes = ["192.168.0.0/24", "192.168.2.0/24"]
    }
    subnet1 = {
      address_prefixes                = ["192.168.1.0/24"]
      default_outbound_access_enabled = false
      delegations = [{
        service_delegation = {
          name = "Microsoft.Web/serverFarms"
        }
      }]
      nat_gateway = {
        id = azurerm_nat_gateway.this.id
      }
      network_security_group = {
        id = azurerm_network_security_group.https.id
      }
      route_table = {
        id = azurerm_route_table.this.id
      }
      service_endpoints = ["Microsoft.Storage", "Microsoft.KeyVault"]
      service_endpoint_policies = {
        policy1 = {
          id = azurerm_subnet_service_endpoint_storage_policy.this.id
        }
      }
      role_assignments = {
        role1 = {
          principal_id               = azurerm_user_assigned_identity.this.principal_id
          role_definition_id_or_name = "Contributor"
        }
      }
    }
  }
}

module "vnet2" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "complete-vnet2-${random_string.naming_suffix.result}"

  location         = azurerm_resource_group.this.location
  parent_id        = azurerm_resource_group.this.id
  address_space    = ["10.0.0.0/27"]
  enable_telemetry = var.enable_telemetry
  encryption = {
    enabled     = true
    enforcement = "AllowUnencrypted"
  }
  peerings = {
    peertovnet1 = {
      remote_virtual_network_resource_id    = module.vnet1.resource_id
      allow_forwarded_traffic               = true
      allow_gateway_transit                 = true
      allow_virtual_network_access          = true
      do_not_verify_remote_gateways         = false
      enable_only_ipv6_peering              = false
      use_remote_gateways                   = false
      create_reverse_peering                = true
      reverse_allow_forwarded_traffic       = false
      reverse_allow_gateway_transit         = false
      reverse_allow_virtual_network_access  = true
      reverse_do_not_verify_remote_gateways = false
      reverse_enable_only_ipv6_peering      = false
      reverse_use_remote_gateways           = false
      sync_remote_address_space_enabled     = true
      sync_remote_address_space_triggers = [
        var.address_space_vnet1,
        var.address_space_vnet2
      ]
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
    resource_group               = "rg-example-${random_string.naming_suffix.result}"
    route_table                  = "rt-example-${random_string.naming_suffix.result}"
    network_ddos_protection_plan = "ddos-example-${random_string.naming_suffix.result}"
    nat_gateway                  = "nat-example-${random_string.naming_suffix.result}"
    network_security_group       = "nsg-example-${random_string.naming_suffix.result}"
    user_assigned_identity       = "id-example-${random_string.naming_suffix.result}"
    log_analytics_workspace      = "law-example-${random_string.naming_suffix.result}"
  }
}
module "example_naming" {
  source           = "../../../naming"
  application_id   = "example"
  environment      = "dev"
  location         = azurerm_resource_group.this.location
  naming_namespace = "complete-${random_string.naming_suffix.result}"
  uniqueness_scope = lower(azurerm_resource_group.this.id)
  resources = {
    storage_account = {
      resource_type = "storage_account"
      key           = "storage_account"
      parent        = lower(azurerm_resource_group.this.id)
    }
  }
}