variable "name" {
  description = "API Management name - globally unique"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group"
  type        = string
}

variable "location" {
  description = "Region"
  type        = string
}

variable "sku_name" {
  description = "BasicV2_1 (lite) or StandardV2_1 (enterprise) - ADR-0003"
  type        = string
  default     = "BasicV2_1"

  validation {
    condition     = can(regex("^(BasicV2|StandardV2)_[0-9]+$", var.sku_name))
    error_message = "ONLY v2 tiers - classic tiers take 30-60 min to create (ADR-0003)."
  }
}

variable "publisher_email" {
  description = "Required by APIM"
  type        = string
  default     = "ai-platform@example.com"
}

variable "backends" {
  description = "Azure OpenAI accounts: key -> endpoint, account id, priority (1 = primary)"
  type = map(object({
    endpoint   = string
    account_id = string
    priority   = number
  }))
}

variable "teams" {
  description = "Team = product + subscription. Limits in tokens"
  type = map(object({
    display_name      = string
    tokens_per_minute = number
    monthly_quota     = number
  }))
}

variable "application_insights_id" {
  description = "Token metrics destination (global layer)"
  type        = string
}

variable "application_insights_connection_string" {
  description = "Connection string - NOT a secret: ingestion needs Entra ID (local auth off)"
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Gateway request logs - metadata ONLY"
  type        = string
}

variable "metric_namespace" {
  description = "Custom metrics namespace in App Insights"
  type        = string
  default     = "ai-gateway"
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}

variable "content_safety" {
  description = "Azure AI Content Safety account - gateway checks chat prompts (Prompt Shields, harm categories)"
  type = object({
    id       = string
    endpoint = string
  })
}

variable "harm_threshold" {
  description = "Block prompts with severity >= this (0-7, EightSeverityLevels) in Hate, SelfHarm, Sexual, Violence"
  type        = number
  default     = 4

  validation {
    condition     = var.harm_threshold >= 0 && var.harm_threshold <= 7
    error_message = "Threshold 0 (strictest) - 7."
  }
}

variable "subnet_id" {
  description = "enterprise: outbound VNet integration (Standard v2 ONLY) - backends via private endpoints. null = lite"
  type        = string
  default     = null
}
