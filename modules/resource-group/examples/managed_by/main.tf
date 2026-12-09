terraform {
  required_version = ">= 1.9, < 2.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5.0, < 4.0.0"
    }
  }
}

provider "azapi" {}

data "azapi_client_config" "current" {}

module "naming" {
  source = "../../../naming"

  application_id   = "example"
  environment      = "dev"
  location         = var.location
  naming_namespace = "managed-by-rg-${random_string.naming_suffix.result}"
  uniqueness_scope = lower("/subscriptions/${data.azapi_client_config.current.subscription_id}")
  resources = {
    manager = {
      resource_type = "resource_group"
      key           = "manager"
      parent        = lower("/subscriptions/${data.azapi_client_config.current.subscription_id}")
    }
  }
}

resource "random_string" "naming_suffix" {
  length  = 8
  upper   = false
  special = false
}

# A second resource group used as the "managing" resource. In a real scenario this would be
# a managed application, Databricks workspace, or another service that owns the lifecycle of
# the managed resource group.
resource "azapi_resource" "manager" {
  location  = var.location
  name      = module.naming.names.manager
  parent_id = "/subscriptions/${data.azapi_client_config.current.subscription_id}"
  type      = "Microsoft.Resources/resourceGroups@2025-04-01"
  body = {
    properties = {}
  }
}

module "resource_group" {
  source = "../../"

  application_id   = "example"
  environment      = "dev"
  naming_namespace = "managed-by-rg-${random_string.naming_suffix.result}"
  location         = var.location
  enable_telemetry = var.enable_telemetry
  managed_by       = azapi_resource.manager.id
}
