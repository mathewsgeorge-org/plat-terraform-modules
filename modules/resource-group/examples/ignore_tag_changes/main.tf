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

# Configure AzureRM in the caller only while upgrading from a module version that used it.

resource "random_string" "naming_suffix" {
  length  = 8
  upper   = false
  special = false
}

module "resource_group" {
  source = "../../"

  application_id     = "example"
  environment        = "dev"
  naming_namespace   = "ignore-tags-rg-${random_string.naming_suffix.result}"
  location           = var.location
  enable_telemetry   = var.enable_telemetry
  ignore_tag_changes = true
  tags = {
    Environment = "Non-Prod"
    Owner       = "Platform"
  }
}
