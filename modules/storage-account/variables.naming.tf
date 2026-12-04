variable "application_id" {
  type        = string
  description = "Application identifier used by the shared naming module."
  nullable    = false
}

variable "environment" {
  type        = string
  description = "Approved environment: dev, test, uat, staging or prod."
  nullable    = false
}

variable "instance" {
  type        = string
  default     = "001"
  description = "Instance discriminator used by the shared naming module."
  nullable    = false
}

variable "naming_namespace" {
  type        = string
  default     = ""
  description = "Optional namespace included in deterministic name hashing."
  nullable    = false
}
