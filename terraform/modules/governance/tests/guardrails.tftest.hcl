# Tests - governance module (mocked Azure, "terraform test" in modules/governance)

mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000" }
  }

  mock_resource "azurerm_policy_definition" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyDefinitions/mock" }
  }

  mock_resource "azurerm_policy_set_definition" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policySetDefinitions/mock" }
  }

  mock_resource "azurerm_resource_group_policy_assignment" {
    defaults = {
      identity = { principal_id = "00000000-0000-0000-0000-000000000001" }
    }
  }
}

variables {
  name                    = "aigw"
  scopes                  = { prod = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-prod", global = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-global" }
  location                = "eastus2"
  allowed_locations       = ["eastus2", "westus3"]
  allowed_models          = ["gpt-4.1-mini", "text-embedding-3-small"]
  allowed_deployment_skus = ["GlobalStandard"]
}

# Test - Cost & security rules block, network gap in lite only reported
run "enforced" {
  command = apply

  assert {
    condition = alltrue([
      for ref in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(ref.parameter_values).effect.value == "Deny"
      if contains(["allowed_models", "allowed_apim_skus", "allowed_search_skus", "private_in_enterprise", "allowed_locations", "ai_no_local_auth", "search_no_local_auth", "storage_no_shared_key"], ref.reference_id)
    ])
    error_message = "Cost & security rules must Deny when enforced."
  }

  assert {
    condition = one([
      for ref in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(ref.parameter_values).effect.value if ref.reference_id == "ai_restrict_network"
    ]) == "Audit"
    error_message = "Public network in lite mode must be reported, NOT blocked."
  }
}

# Test - Approved models passed to the rule
run "approved_models" {
  command = apply

  assert {
    condition = one([
      for ref in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(ref.parameter_values).models.value if ref.reference_id == "allowed_models"
    ]) == ["gpt-4.1-mini", "text-embedding-3-small"]
    error_message = "Allowed models must come from variable."
  }

  assert {
    condition     = jsondecode(azurerm_policy_definition.custom["allowed_models"].policy_rule).if.allOf[0].equals == "Microsoft.CognitiveServices/accounts/deployments"
    error_message = "Model rule must target deployments."
  }

  assert {
    condition     = azurerm_policy_definition.custom["allowed_models"].mode == "All"
    error_message = "Deployments are child resources - mode must be All."
  }
}

# Test - One assignment & tag remediation identity per scope
run "assignments" {
  command = apply

  assert {
    condition     = length(azurerm_resource_group_policy_assignment.guardrails) == 2 && length(azurerm_role_assignment.guardrails) == 2
    error_message = "Every scope needs assignment & role for its identity."
  }

  assert {
    condition = length([
      for ref in azurerm_policy_set_definition.guardrails.policy_definition_reference : ref if startswith(ref.reference_id, "inherit_")
    ]) == 2
    error_message = "project & cost-center must be inherited from resource group."
  }
}

# Test - Report-only mode blocks nothing
run "audit_only" {
  command = apply

  variables {
    enforce = false
  }

  assert {
    condition = alltrue([
      for ref in azurerm_policy_set_definition.guardrails.policy_definition_reference :
      jsondecode(ref.parameter_values).effect.value == "Audit" if can(jsondecode(ref.parameter_values).effect)
    ])
    error_message = "enforce = false must turn every rule into Audit."
  }
}
