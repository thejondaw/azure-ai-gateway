variable "subscription_id" {
  description = "Azure subscription"
  type        = string
}

variable "location" {
  description = "Primary region (ADR-0002)"
  type        = string
}

variable "allowed_locations" {
  description = "Policy: regions allowed for platform resources"
  type        = list(string)
}

variable "github_oidc_subject_prefix" {
  description = "GitHub OIDC subject prefix: repo:<owner>/<repo> (or immutable form)"
  type        = string
}

variable "state_storage_account_id" {
  description = "Terraform state account (created by bootstrap)"
  type        = string
}

variable "alert_email" {
  description = "Budget & alert notifications. Empty = NO email"
  type        = string
  default     = ""
  sensitive   = true
}

variable "monthly_budget" {
  description = "Subscription budget, USD"
  type        = number
  default     = 20
}

variable "allowed_models" {
  description = "Policy: Azure OpenAI models allowed (ADR-0002)"
  type        = list(string)
  default     = ["gpt-4.1-mini", "text-embedding-3-small"]
}

variable "allowed_deployment_skus" {
  description = "Policy: deployment types allowed"
  type        = list(string)
  default     = ["GlobalStandard"]
}

variable "token_prices" {
  description = "USD per 1M tokens by deployment name - chargeback (ADR-0005)"
  type = map(object({
    input        = number
    cached_input = number
    output       = number
  }))
}

variable "search_location" {
  description = "AI Search region - eastus2 had NO capacity for new services (2026-12)"
  type        = string
}
