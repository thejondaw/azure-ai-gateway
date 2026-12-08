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

variable "location" {
  description = "Primary region (ADR-0002)"
  type        = string
}

variable "failover_location" {
  description = "Second Azure OpenAI account - pool failover"
  type        = string
}

variable "deployments" {
  description = "Model deployments in EVERY region - names are the API path (ADR-0002)"
  type = map(object({
    model    = string
    version  = string
    sku      = optional(string, "GlobalStandard")
    capacity = number
  }))
}

variable "teams" {
  description = "Team = APIM product + subscription with token limits"
  type = map(object({
    display_name      = string
    tokens_per_minute = number
    monthly_quota     = number
  }))
}
