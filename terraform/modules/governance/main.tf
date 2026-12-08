# AI platform guardrails: ONE initiative, assigned to each platform resource group
# Deny = cost & security rules. Audit = shows in compliance dashboard, blocks nothing

locals {
  effect = var.enforce ? "Deny" : "Audit"

  builtin = {
    allowed_locations      = "e56962a6-4747-49cd-b67b-bf8b01975c4c"
    ai_no_local_auth       = "71ef260a-8f18-47b7-abcb-62d0673d94dc"
    ai_restrict_network    = "037eea7a-bd0a-46c5-9a66-03aea78705d3"
    search_no_local_auth   = "6300012e-e9a4-4649-b41f-a85f5c43be91"
    storage_no_shared_key  = "8c6a50c6-9ffd-4ae7-986f-5fa6111f9a54"
    inherit_tag_if_missing = "ea3f2387-9b95-492a-a190-fcdc54f7b070"
  }

  # Modify (tag inheritance) needs Contributor - set by the built-in definition
  contributor_role = "b24988ac-6180-42a0-ab88-20f7382dd24c"

  custom = {
    allowed_models = {
      display_name = "Allowed Azure OpenAI models & deployment types"
      description  = "Only approved models; expensive or retired models are blocked"
      rule = {
        allOf = [
          { field = "type", equals = "Microsoft.CognitiveServices/accounts/deployments" },
          {
            anyOf = [
              { field = "Microsoft.CognitiveServices/accounts/deployments/model.name", notIn = "[parameters('models')]" },
              { field = "Microsoft.CognitiveServices/accounts/deployments/sku.name", notIn = "[parameters('skus')]" },
            ]
          },
        ]
      }
      parameters = { models = var.allowed_models, skus = var.allowed_deployment_skus }
    }

    allowed_apim_skus = {
      display_name = "Allowed API Management tiers"
      description  = "Only v2 tiers - classic tiers take 30-60 min to create & cost more"
      rule = {
        allOf = [
          { field = "type", equals = "Microsoft.ApiManagement/service" },
          { field = "Microsoft.ApiManagement/service/sku.name", notIn = "[parameters('skus')]" },
        ]
      }
      parameters = { skus = var.allowed_apim_skus }
    }

    allowed_search_skus = {
      display_name = "Allowed AI Search tiers"
      description  = "Only free & basic - cost guard"
      rule = {
        allOf = [
          { field = "type", equals = "Microsoft.Search/searchServices" },
          { field = "Microsoft.Search/searchServices/sku.name", notIn = "[parameters('skus')]" },
        ]
      }
      parameters = { skus = var.allowed_search_skus }
    }

    # network-mode tag set by Terraform from var.network_mode (ADR-0004)
    private_in_enterprise = {
      display_name = "Enterprise mode: AI data services without public access"
      description  = "Resources tagged network-mode=enterprise must disable public network access"
      rule = {
        allOf = [
          { field = "tags['network-mode']", equals = "enterprise" },
          {
            anyOf = [
              {
                allOf = [
                  { field = "type", equals = "Microsoft.CognitiveServices/accounts" },
                  { field = "Microsoft.CognitiveServices/accounts/publicNetworkAccess", notEquals = "Disabled" },
                ]
              },
              {
                allOf = [
                  { field = "type", equals = "Microsoft.Search/searchServices" },
                  { field = "Microsoft.Search/searchServices/publicNetworkAccess", notEquals = "Disabled" },
                ]
              },
              {
                allOf = [
                  { field = "type", equals = "Microsoft.Storage/storageAccounts" },
                  { field = "Microsoft.Storage/storageAccounts/publicNetworkAccess", notEquals = "Disabled" },
                ]
              },
            ]
          },
        ]
      }
      parameters = {}
    }
  }
}

resource "azurerm_policy_definition" "custom" {
  for_each = local.custom

  name         = "${var.name}-${replace(each.key, "_", "-")}"
  display_name = each.value.display_name
  description  = each.value.description
  policy_type  = "Custom"
  mode         = "All" # Deployments are child resources - NOT "Indexed"
  metadata     = jsonencode({ category = "AI Platform" })

  parameters = jsonencode(merge(
    { effect = { type = "String", allowedValues = ["Audit", "Deny", "Disabled"], defaultValue = "Deny" } },
    { for key, _ in each.value.parameters : key => { type = "Array" } },
  ))

  policy_rule = jsonencode({
    "if"   = each.value.rule
    "then" = { effect = "[parameters('effect')]" }
  })
}

resource "azurerm_policy_set_definition" "guardrails" {
  name         = "${var.name}-guardrails"
  display_name = "AI platform guardrails"
  description  = "Regions, approved models & tiers, no keys, private network in enterprise mode, FinOps tags"
  policy_type  = "Custom"
  metadata     = jsonencode({ category = "AI Platform" })

  dynamic "policy_definition_reference" {
    for_each = local.custom
    content {
      reference_id         = policy_definition_reference.key
      policy_definition_id = azurerm_policy_definition.custom[policy_definition_reference.key].id
      parameter_values = jsonencode(merge(
        { effect = { value = local.effect } },
        { for key, value in policy_definition_reference.value.parameters : key => { value = value } },
      ))
    }
  }

  policy_definition_reference {
    reference_id         = "allowed_locations"
    policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${local.builtin.allowed_locations}"
    parameter_values = jsonencode({
      listOfAllowedLocations = { value = var.allowed_locations }
      effect                 = { value = local.effect }
    })
  }

  # No keys anywhere (ADR-0006)
  dynamic "policy_definition_reference" {
    for_each = { for key in ["ai_no_local_auth", "search_no_local_auth", "storage_no_shared_key"] : key => local.builtin[key] }
    content {
      reference_id         = policy_definition_reference.key
      policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${policy_definition_reference.value}"
      parameter_values     = jsonencode({ effect = { value = local.effect } })
    }
  }

  # Report ONLY - lite mode is public by design, dashboard shows the gap (ADR-0004)
  policy_definition_reference {
    reference_id         = "ai_restrict_network"
    policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${local.builtin.ai_restrict_network}"
    parameter_values     = jsonencode({ effect = { value = "Audit" } })
  }

  dynamic "policy_definition_reference" {
    for_each = toset(var.inherited_tags)
    content {
      reference_id         = "inherit_${replace(policy_definition_reference.key, "-", "_")}"
      policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${local.builtin.inherit_tag_if_missing}"
      parameter_values     = jsonencode({ tagName = { value = policy_definition_reference.key } })
    }
  }
}

resource "azurerm_resource_group_policy_assignment" "guardrails" {
  for_each = var.scopes

  name                 = "${var.name}-guardrails"
  display_name         = "AI platform guardrails"
  resource_group_id    = each.value
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
  location             = var.location

  identity {
    type = "SystemAssigned" # Tag inheritance (Modify)
  }

  non_compliance_message {
    content = "Blocked by AI platform guardrails - see docs/adr/0009-governance.md"
  }

  non_compliance_message {
    policy_definition_reference_id = "allowed_models"
    content                        = "Model or deployment type not approved: ${join(", ", var.allowed_models)} / ${join(", ", var.allowed_deployment_skus)}"
  }

  non_compliance_message {
    policy_definition_reference_id = "allowed_locations"
    content                        = "Region not allowed: ${join(", ", var.allowed_locations)} ONLY"
  }
}

resource "azurerm_role_assignment" "guardrails" {
  for_each = var.scopes

  scope              = each.value
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${local.contributor_role}"
  principal_id       = azurerm_resource_group_policy_assignment.guardrails[each.key].identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

# Full role ID - Azure returns it with subscription prefix; short form = replace on EVERY apply
data "azurerm_subscription" "current" {}
