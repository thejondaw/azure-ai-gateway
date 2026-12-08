output "url" {
  description = "App URL"
  value       = "https://${azurerm_container_app.main.ingress[0].fqdn}"
}

output "principal_id" {
  description = "App managed identity"
  value       = azurerm_container_app.main.identity[0].principal_id
}
