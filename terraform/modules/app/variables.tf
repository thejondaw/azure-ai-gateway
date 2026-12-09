variable "name" {
  description = "Prefix of resource names"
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

variable "image" {
  description = "Container image - GHCR, public"
  type        = string

  validation {
    condition     = startswith(var.image, "ghcr.io/")
    error_message = "Image from GHCR only - built by App workflow."
  }
}

variable "gateway_url" {
  description = "AI gateway - the ONLY way to models"
  type        = string
}

variable "team_key" {
  description = "Team subscription key on the gateway - Container App secret"
  type        = string
  sensitive   = true
}

variable "search_id" {
  description = "AI Search service - app gets Search Index Data Reader"
  type        = string
}

variable "search_endpoint" {
  description = "https://<name>.search.windows.net"
  type        = string
}

variable "env" {
  description = "Extra environment variables (index, deployments)"
  type        = map(string)
  default     = {}
}

variable "log_analytics_workspace_id" {
  description = "App console & system logs"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "enterprise: environment in VNet (workload profiles, /27 delegated to Microsoft.App/environments). null = lite"
  type        = string
  default     = null
}

variable "assistant_key" {
  description = "Gateway key of team assistant - general chat, own chargeback line"
  type        = string
  sensitive   = true
}

variable "sign_in" {
  description = "Easy Auth with Entra ID: tenant users ONLY. null = open (tests)"
  type = object({
    client_id = string
    tenant_id = string
  })
  default = null
}
