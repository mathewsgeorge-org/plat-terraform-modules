variable "application_id" {
  type        = string
  description = "Application identifier, 1-32 ASCII letters, numbers or hyphens; must start with a letter."
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,31}$", lower(var.application_id)))
    error_message = "application_id must start with a letter and contain 1-32 letters, numbers or hyphens, without whitespace."
  }
}

variable "environment" {
  type        = string
  description = "Environment: dev, test, uat, staging or prod."
  nullable    = false

  validation {
    condition     = contains(["dev", "test", "uat", "staging", "prod"], var.environment)
    error_message = "environment must be dev, test, uat, staging or prod."
  }
}

variable "location" {
  type        = string
  description = "Canonical Azure location identifier. See the supported region map in the naming documentation."
  nullable    = false

  validation {
    condition     = contains(keys(local.regions), var.location)
    error_message = "location must be one of: westeurope, northeurope, uksouth, ukwest, eastus, eastus2, westus2, westus3."
  }
}

variable "instance" {
  type        = string
  default     = "001"
  description = "Stable instance discriminator, 1-12 ASCII letters, numbers or hyphens."
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,11}$", lower(var.instance)))
    error_message = "instance must contain 1-12 letters, numbers or hyphens and start with a letter or number."
  }
}

variable "naming_namespace" {
  type        = string
  default     = ""
  description = "Optional stable organizational discriminator included in the hash; changing it renames generated resources."
  nullable    = false

  validation {
    condition     = can(regex("^[a-zA-Z0-9._-]{0,64}$", var.naming_namespace))
    error_message = "naming_namespace must contain at most 64 ASCII letters, numbers, periods, underscores or hyphens."
  }
}

variable "uniqueness_scope" {
  type        = string
  description = "Stable deployment scope: the full subscription resource ID for resource groups, otherwise normally the full resource-group ID. Included in every generated name's hash."
  nullable    = false

  validation {
    condition     = length(trimspace(var.uniqueness_scope)) > 0
    error_message = "uniqueness_scope must not be empty or whitespace."
  }
}

variable "resources" {
  type = map(object({
    resource_type = string
    key           = optional(string, "")
    parent        = optional(string, "")
    name          = optional(string)
    scope         = optional(string)
  }))
  description = "Naming requests keyed by stable logical IDs. key discriminates siblings; parent identifies their owner; name is an unchanged explicit override; scope overrides duplicate-detection scope."
  nullable    = false

  validation {
    condition     = alltrue([for resource in var.resources : contains(keys(local.rules), resource.resource_type)])
    error_message = "Each resource_type must be supported by this module; see README.md for the supported types."
  }

  validation {
    condition     = alltrue([for resource in var.resources : resource.scope == null ? true : length(trimspace(resource.scope)) > 0])
    error_message = "An explicit resource scope must not be empty or whitespace."
  }
}
