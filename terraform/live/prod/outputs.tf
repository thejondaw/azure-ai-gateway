output "network_mode" {
  description = "lite | enterprise"
  value       = var.network_mode
}

output "resource_group" {
  description = "Prod resource group"
  value       = data.azurerm_resource_group.prod.name
}

output "gateway_name" {
  description = "API Management name"
  value       = module.gateway.name
}

output "gateway_url" {
  description = "Azure OpenAI SDK endpoint = <gateway_url>, path /openai"
  value       = module.gateway.gateway_url
}

output "team_subscription_ids" {
  description = "team -> APIM subscription ID (keys via listSecrets, NEVER in outputs)"
  value       = module.gateway.team_subscription_ids
}

output "openai_accounts" {
  description = "region -> account name"
  value       = { for key, account in module.openai : key => account.name }
}

output "app_url" {
  description = "RAG demo app"
  value       = module.app.url
}

output "indexer_job" {
  description = "RAG indexer - make rag-data"
  value       = module.app.indexer_job
}

output "private_endpoint_ips" {
  description = "enterprise: PaaS private IPs"
  value       = local.lite ? {} : module.network[0].private_endpoint_ips
}
