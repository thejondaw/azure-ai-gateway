variable "subscription_id" {
  description = "Azure subscription"
  type        = string
}

variable "network_mode" {
  description = "lite - public endpoints, Entra ID ONLY. enterprise - private endpoints, VNet (ADR-0004)"
  type        = string
  default     = "lite"

  validation {
    condition     = contains(["lite", "enterprise"], var.network_mode)
    error_message = "network_mode must be lite or enterprise."
  }
}
