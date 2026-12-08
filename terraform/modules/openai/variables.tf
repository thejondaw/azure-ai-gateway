variable "name" {
  description = "Account name & custom subdomain (Entra ID auth needs subdomain)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$", var.name))
    error_message = "Lowercase letters, digits & hyphens, 3-64 chars."
  }
}

variable "resource_group_name" {
  description = "Resource group"
  type        = string
}

variable "location" {
  description = "Region - quota is per region (ADR-0002)"
  type        = string
}

variable "public_network_access_enabled" {
  description = "lite = true (Entra ID ONLY), enterprise = false (private endpoint)"
  type        = bool
  default     = true
}

variable "deployments" {
  description = "Model deployments: name -> model, version, sku (deployment type), capacity (thousands TPM)"
  type = map(object({
    model    = string
    version  = string
    sku      = optional(string, "GlobalStandard")
    capacity = number
  }))
}

variable "log_analytics_workspace_id" {
  description = "Audit & request metadata logs"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
