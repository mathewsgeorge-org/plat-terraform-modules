variable "naming_context" {
  type = object({
    application_id   = string
    environment      = string
    location         = string
    instance         = optional(string, "001")
    naming_namespace = optional(string, "")
    key              = optional(string, "default")
  })
  default     = null
  description = "Optional shared naming context. Without it, name and (when enabled) reverse_name must be explicit. With it, omitted names are generated and explicit overrides are validated."

  validation {
    condition     = var.naming_context != null || var.name != null
    error_message = "Supply name or naming_context for a standalone peering."
  }
  validation {
    condition     = var.naming_context != null || !var.create_reverse_peering || var.reverse_name != null
    error_message = "Supply reverse_name or naming_context when creating a reverse peering."
  }
}
