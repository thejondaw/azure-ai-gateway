# Tests - Azure OpenAI module (mocked Azure, "terraform test" in modules/openai)

mock_provider "azurerm" {
  mock_resource "azurerm_cognitive_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/aigw-test" }
  }
}

variables {
  name                       = "aigw-eastus2-test"
  resource_group_name        = "rg-test"
  location                   = "eastus2"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
  deployments = {
    "gpt-4.1-mini" = { model = "gpt-4.1-mini", version = "2025-04-14", capacity = 50 }
  }
}

# Test - NO keys, Entra ID needs custom subdomain
run "no_keys" {
  command = plan

  assert {
    condition     = azurerm_cognitive_account.main.local_auth_enabled == false
    error_message = "Key access must be disabled (ADR-0006)."
  }

  assert {
    condition     = azurerm_cognitive_account.main.custom_subdomain_name == var.name
    error_message = "Entra ID auth needs custom subdomain."
  }

  assert {
    condition     = azurerm_cognitive_account.main.outbound_network_access_restricted
    error_message = "Outbound access must be restricted (data loss prevention)."
  }
}

# Test - Model pinned, default deployment type GlobalStandard
run "deployment" {
  command = plan

  assert {
    condition     = azurerm_cognitive_deployment.main["gpt-4.1-mini"].version_upgrade_option == "NoAutoUpgrade"
    error_message = "Model version changes ONLY by PR."
  }

  assert {
    condition     = azurerm_cognitive_deployment.main["gpt-4.1-mini"].sku[0].name == "GlobalStandard"
    error_message = "Default deployment type must be GlobalStandard (ADR-0002)."
  }
}

# Test - enterprise: public access closed
run "private" {
  command = plan

  variables {
    public_network_access_enabled = false
  }

  assert {
    condition     = !azurerm_cognitive_account.main.public_network_access_enabled && azurerm_cognitive_account.main.network_acls[0].default_action == "Deny"
    error_message = "Private mode must close public access."
  }
}

# Test - Name validation
run "invalid_name" {
  command = plan

  variables {
    name = "AIGW_Invalid"
  }

  expect_failures = [var.name]
}
