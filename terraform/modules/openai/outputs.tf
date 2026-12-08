output "id" {
  description = "Account ID - role assignments"
  value       = azurerm_cognitive_account.main.id
}

output "name" {
  description = "Account name"
  value       = azurerm_cognitive_account.main.name
}

output "endpoint" {
  description = "https://<name>.openai.azure.com/"
  value       = azurerm_cognitive_account.main.endpoint
}

output "deployments" {
  description = "Deployment names"
  value       = keys(azurerm_cognitive_deployment.main)
}
