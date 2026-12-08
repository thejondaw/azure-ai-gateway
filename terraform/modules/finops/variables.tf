variable "name" {
  description = "Prefix of resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group - persistent (global layer)"
  type        = string
}

variable "location" {
  description = "Region"
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Token metrics (AppMetrics) & gateway logs"
  type        = string
}

variable "teams" {
  description = "config/teams.yaml"
  type = map(object({
    display_name      = string
    tokens_per_minute = number
    monthly_quota     = number
  }))
}

variable "prices" {
  description = "USD per 1M tokens by deployment name (ADR-0005)"
  type = map(object({
    input        = number
    cached_input = number
    output       = number
  }))
}

variable "burn_threshold" {
  description = "Alert when last 24 h tokens >= this % of daily share (monthly quota / 30)"
  type        = number
  default     = 80
}

variable "action_group_id" {
  description = "Alert receivers"
  type        = string
}

variable "reader_principal_ids" {
  description = "Groups that see dashboard & its data: key -> object ID"
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
