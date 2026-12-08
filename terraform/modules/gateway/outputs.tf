output "name" {
  description = "API Management name"
  value       = azurerm_api_management.main.name
}

output "gateway_url" {
  description = "Base URL for Azure OpenAI SDKs: <gateway_url>/openai"
  value       = azurerm_api_management.main.gateway_url
}

output "principal_id" {
  description = "Gateway managed identity"
  value       = azurerm_api_management.main.identity[0].principal_id
}

output "team_subscription_ids" {
  description = "team -> APIM subscription ID. Keys: az rest .../listSecrets - NEVER in outputs"
  value       = { for team, sub in azurerm_api_management_subscription.team : team => sub.id }
}

output "team_keys" {
  description = "team -> primary subscription key (apps of the team)"
  value       = { for team, s in azurerm_api_management_subscription.team : team => s.primary_key }
  sensitive   = true
}
