output "initiative_id" {
  description = "AI platform guardrails initiative"
  value       = azurerm_policy_set_definition.guardrails.id
}

output "assignment_ids" {
  description = "Assignment per guarded resource group"
  value       = { for key, assignment in azurerm_resource_group_policy_assignment.guardrails : key => assignment.id }
}
