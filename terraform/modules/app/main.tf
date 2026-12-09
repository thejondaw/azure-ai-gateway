# RAG demo app on Container Apps: scale to zero = 0 USD idle (ADR-0005)
# Models ONLY through gateway with team key, Search with managed identity

locals {
  search_index_reader      = "1407120a-92aa-4202-b7e9-c0e197c71c8f" # Search Index Data Reader - app
  search_index_contributor = "8ebe5a00-799e-43f5-93ac-243d3dce84a7" # Search Index Data Contributor - indexer
  search_service_contrib   = "7ca78c08-252a-4471-8644-bb5ff32d4ba0" # Search Service Contributor - indexer creates index

  # Same config for app & indexer job
  env = merge(var.env, { GATEWAY_URL = var.gateway_url, SEARCH_ENDPOINT = var.search_endpoint })
}

# Logs via diagnostic setting - environment NEVER gets workspace shared key
resource "azurerm_container_app_environment" "main" {
  name                = "cae-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  logs_destination    = "azure-monitor"
  tags                = var.tags

  # enterprise: inside VNet - reaches private Search & gateway path; ingress stays public (demo UI)
  infrastructure_subnet_id = var.subnet_id

  # Azure adds it to EVERY new environment - declared, or Terraform drifts on each apply
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption" # Pay per use, scale to zero
  }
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
  workload_profile_name        = "Consumption"
  tags                         = var.tags

  identity {
    type = "SystemAssigned"
  }

  secret {
    name  = "team-key"
    value = var.team_key
  }

  secret {
    name  = "assistant-key"
    value = var.assistant_key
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
        name        = "ASSISTANT_KEY"
        secret_name = "assistant-key"
      }

      dynamic "env" {
        for_each = local.env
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

# Indexer: runs INSIDE network (enterprise Search is private). Started by make rag-data
resource "azurerm_container_app_job" "indexer" {
  name                         = "caj-${var.name}-indexer"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = var.resource_group_name
  location                     = var.location
  replica_timeout_in_seconds   = 300
  replica_retry_limit          = 1
  workload_profile_name        = "Consumption"
  tags                         = var.tags

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type = "SystemAssigned"
  }

  secret {
    name  = "team-key"
    value = var.team_key
  }

  template {
    container {
      name    = "indexer"
      image   = var.image
      command = ["python", "indexer.py"]
      cpu     = 0.25
      memory  = "0.5Gi"

      env {
        name        = "TEAM_KEY"
        secret_name = "team-key"
      }

      dynamic "env" {
        for_each = local.env
        content {
          name  = env.key
          value = env.value
        }
      }
    }
  }
}

resource "azurerm_role_assignment" "indexer" {
  for_each = { index = local.search_index_contributor, schema = local.search_service_contrib }

  scope              = var.search_id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${each.value}"
  principal_id       = azurerm_container_app_job.indexer.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

# Sign-in: Easy Auth in front of app - unauthenticated users -> Entra login. NO client secret: ID token (browser), bearer token (CI evals)
resource "azapi_resource" "sign_in" {
  count = var.sign_in == null ? 0 : 1

  type      = "Microsoft.App/containerApps/authConfigs@2024-03-01"
  name      = "current"
  parent_id = azurerm_container_app.main.id

  body = {
    properties = {
      platform = { enabled = true }
      globalValidation = {
        unauthenticatedClientAction = "RedirectToLoginPage"
        redirectToProvider          = "azureactivedirectory"
        excludedPaths               = ["/healthz"]
      }
      identityProviders = {
        azureActiveDirectory = {
          enabled = true
          registration = {
            clientId     = var.sign_in.client_id
            openIdIssuer = "https://login.microsoftonline.com/${var.sign_in.tenant_id}/v2.0"
          }
          validation = {
            allowedAudiences = [var.sign_in.client_id, "api://${var.sign_in.client_id}"]
          }
        }
      }
    }
  }
}
