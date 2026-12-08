# Azure OpenAI account: Entra ID ONLY - NO keys (ADR-0006). Called once per region (ADR-0002)

resource "azurerm_cognitive_account" "main" {
  name                               = var.name
  location                           = var.location
  resource_group_name                = var.resource_group_name
  kind                               = "OpenAI"
  sku_name                           = "S0"
  custom_subdomain_name              = var.name
  local_auth_enabled                 = false # Policy denies keys anyway
  public_network_access_enabled      = var.public_network_access_enabled
  outbound_network_access_restricted = true # DLP: model can't call out (no "on your data" sources)
  tags                               = var.tags

  network_acls {
    default_action = var.public_network_access_enabled ? "Allow" : "Deny"
  }

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cognitive_deployment" "main" {
  for_each = var.deployments

  name                   = each.key
  cognitive_account_id   = azurerm_cognitive_account.main.id
  version_upgrade_option = "NoAutoUpgrade" # Model changes ONLY by PR
  rai_policy_name        = "Microsoft.DefaultV2"

  model {
    format  = "OpenAI"
    name    = each.value.model
    version = each.value.version
  }

  sku {
    name     = each.value.sku
    capacity = each.value.capacity
  }
}

# Metadata ONLY: who, when, which deployment, status. Prompts NOT logged by Azure OpenAI
resource "azurerm_monitor_diagnostic_setting" "main" {
  name                       = "audit"
  target_resource_id         = azurerm_cognitive_account.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "Audit"
  }

  enabled_log {
    category = "RequestResponse"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
