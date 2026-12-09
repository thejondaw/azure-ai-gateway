output "deploy_client_id" {
  description = "AZURE_CLIENT_ID - apply & destroy (environment prod)"
  value       = azurerm_user_assigned_identity.github["deploy"].client_id
}

output "plan_client_id" {
  description = "AZURE_PLAN_CLIENT_ID - read-only plan on pull requests"
  value       = azurerm_user_assigned_identity.github["plan"].client_id
}

output "finops_workbook_id" {
  description = "Cost by team dashboard - Azure portal > Monitor > Workbooks"
  value       = module.finops.workbook_id
}

output "search_endpoint" {
  description = "RAG index endpoint"
  value       = "https://${azurerm_search_service.main.name}.search.windows.net"
}

output "content_safety_endpoint" {
  description = "Content Safety - gateway backend"
  value       = azurerm_cognitive_account.content_safety.endpoint
}

output "assistant_client_id" {
  description = "Entra app of AI assistant - Easy Auth & evals token audience"
  value       = azuread_application.assistant.client_id
}

output "assistant_object_id" {
  description = "Entra app object ID - CI sets redirect URI"
  value       = azuread_application.assistant.object_id
}
