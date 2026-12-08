output "workbook_id" {
  description = "Chargeback workbook"
  value       = azurerm_application_insights_workbook.chargeback.id
}

output "burn_alert_id" {
  description = "Team burn rate alert"
  value       = azurerm_monitor_scheduled_query_rules_alert_v2.burn.id
}
