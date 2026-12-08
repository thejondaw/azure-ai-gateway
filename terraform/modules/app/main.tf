# RAG demo app on Container Apps: scale to zero = 0 USD idle (ADR-0005)
# Models ONLY through gateway with team key, Search with managed identity

locals {
  search_index_reader = "1407120a-92aa-4202-b7e9-c0e197c71c8f" # Search Index Data Reader
}

# Logs via diagnostic setting - environment NEVER gets workspace shared key
resource "azurerm_container_app_environment" "main" {
  name                = "cae-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  logs_destination    = "azure-monitor"
  tags                = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "environment" {
  name                       = "logs"
  target_resource_id         = azurerm_container_app_environment.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }
}

resource "azurerm_container_app" "main" {
  name                         = "ca-${var.name}-rag"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = var.resource_group_name
  revision_mode                = "Single"
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  secret {
    name  = "team-key"
    value = var.team_key
  }

  ingress {
    external_enabled = true
    target_port      = 8000
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0 # Idle = 0 USD, first request ~10 s cold start
    max_replicas = 1

    container {
      name   = "app"
      image  = var.image
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name        = "TEAM_KEY"
        secret_name = "team-key"
      }

      env {
        name  = "GATEWAY_URL"
        value = var.gateway_url
      }

      env {
        name  = "SEARCH_ENDPOINT"
        value = var.search_endpoint
      }

      dynamic "env" {
        for_each = var.env
        content {
          name  = env.key
          value = env.value
        }
      }

      liveness_probe {
        transport = "HTTP"
        path      = "/healthz"
        port      = 8000
      }
    }
  }
}

resource "azurerm_role_assignment" "search" {
  scope              = var.search_id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${local.search_index_reader}"
  principal_id       = azurerm_container_app.main.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

# Full role ID - Azure returns it with subscription prefix; short form = replace on EVERY apply
data "azurerm_subscription" "current" {}
