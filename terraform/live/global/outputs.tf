output "deploy_client_id" {
  description = "AZURE_CLIENT_ID - apply & destroy (environment prod)"
  value       = azurerm_user_assigned_identity.github["deploy"].client_id
}

output "plan_client_id" {
  description = "AZURE_PLAN_CLIENT_ID - read-only plan on pull requests"
  value       = azurerm_user_assigned_identity.github["plan"].client_id
}
