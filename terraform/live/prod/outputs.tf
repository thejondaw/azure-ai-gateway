output "network_mode" {
  description = "lite | enterprise"
  value       = var.network_mode
}

output "resource_group" {
  description = "Prod resource group"
  value       = data.azurerm_resource_group.prod.name
}

output "tags" {
  description = "Tags of every resource - FinOps & Policy"
  value       = local.tags
}
