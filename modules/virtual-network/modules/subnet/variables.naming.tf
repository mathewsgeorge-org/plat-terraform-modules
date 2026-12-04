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
  description = "Optional shared naming context. Without it, name and every delegation label must be explicit. With it, omitted names are generated; explicit overrides are validated."

  validation {
    condition     = var.naming_context != null || var.name != null
    error_message = "Supply name or naming_context for a standalone subnet."
  }
  validation {
    condition     = var.naming_context != null || alltrue([for delegation in coalesce(var.delegations, var.delegation, []) : delegation.name != null])
    error_message = "Delegation labels must be explicit when naming_context is not supplied."
  }
}
