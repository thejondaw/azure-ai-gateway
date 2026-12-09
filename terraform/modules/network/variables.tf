variable "name" {
  description = "Prefix of resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group"
  type        = string
}

variable "location" {
  description = "Region - same as API Management (integration requirement)"
  type        = string
}

variable "address_space" {
  description = "VNet CIDR, /24 - 3 subnets of /27 + room"
  type        = string
  default     = "10.20.0.0/24"
}

variable "private_endpoints" {
  description = "key -> PaaS resource reached ONLY privately. zone: openai | cognitive | search"
  type = map(object({
    resource_id = string
    subresource = string
    zone        = string
  }))
  default = {}

  validation {
    condition     = alltrue([for pe in values(var.private_endpoints) : contains(["openai", "cognitive", "search"], pe.zone)])
    error_message = "zone: openai | cognitive | search."
  }
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
