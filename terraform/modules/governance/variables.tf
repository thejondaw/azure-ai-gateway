variable "name" {
  description = "Prefix of policy names"
  type        = string
}

variable "scopes" {
  description = "Resource groups guarded by the initiative: key -> RG id"
  type        = map(string)
}

variable "location" {
  description = "Region of assignment identities"
  type        = string
}

variable "allowed_locations" {
  description = "Regions allowed for resources"
  type        = list(string)
}

variable "allowed_models" {
  description = "Azure OpenAI models allowed in deployments"
  type        = list(string)
}

variable "allowed_deployment_skus" {
  description = "Deployment types: GlobalStandard, DataZoneStandard, Standard"
  type        = list(string)
}

variable "allowed_apim_skus" {
  description = "API Management tiers - ONLY fast-provisioning v2 (ADR-0003)"
  type        = list(string)
  default     = ["BasicV2", "StandardV2"]
}

variable "allowed_search_skus" {
  description = "AI Search tiers"
  type        = list(string)
  default     = ["free", "basic"]
}

variable "inherited_tags" {
  description = "Tags copied from resource group to resources missing them (FinOps)"
  type        = list(string)
  default     = ["project", "cost-center"]
}

variable "enforce" {
  description = "false = every rule reports, nothing blocked"
  type        = bool
  default     = true
}
