# AI gateway: API Management v2 in front of Azure OpenAI (ADR-0003)
# Team = product + subscription. Gateway -> models with managed identity, teams NEVER see model keys

locals {
  openai_user       = "5e0bd9bd-7b93-4f28-af87-19fc36ad61bd" # Cognitive Services OpenAI User
  metrics_publisher = "3913510d-42f4-4e42-8a64-420c390055eb" # Monitoring Metrics Publisher
  cognitive_user    = "a97b65f3-24c7-4388-baec-2e87135dc908" # Cognitive Services User - Content Safety
  pool              = "openai-pool"
}

resource "azurerm_api_management" "main" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  publisher_name      = "AI Platform"
  publisher_email     = var.publisher_email
  sku_name            = var.sku_name
  tags                = var.tags

  # Outbound integration: inbound stays public (team key), calls to models go through VNet
  virtual_network_type = var.subnet_id == null ? "None" : "External"

  dynamic "virtual_network_configuration" {
    for_each = var.subnet_id == null ? [] : [var.subnet_id]
    content {
      subnet_id = virtual_network_configuration.value
    }
  }

  identity {
    type = "SystemAssigned"
  }

  lifecycle {
    precondition {
      condition     = var.subnet_id == null || startswith(var.sku_name, "StandardV2")
      error_message = "VNet integration needs Standard v2 - Basic v2 has none (ADR-0003)."
    }
  }
}

resource "azurerm_role_assignment" "openai" {
  for_each = var.backends

  scope              = each.value.account_id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${local.openai_user}"
  principal_id       = azurerm_api_management.main.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

# Token metrics: App Insights local auth is off - logger uses managed identity
resource "azurerm_role_assignment" "metrics" {
  scope              = var.application_insights_id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${local.metrics_publisher}"
  principal_id       = azurerm_api_management.main.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

resource "azurerm_api_management_logger" "appinsights" {
  name                = "appinsights"
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  resource_id         = var.application_insights_id

  application_insights {
    connection_string  = var.application_insights_connection_string
    identity_client_id = "SystemAssigned"
  }

  depends_on = [azurerm_role_assignment.metrics]
}

# Backends: one per region. Circuit breaker trips on 429/5xx, honors Retry-After
resource "azurerm_api_management_backend" "openai" {
  for_each = var.backends

  name                = "openai-${each.key}"
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  protocol            = "http"
  url                 = "${trimsuffix(each.value.endpoint, "/")}/openai"

  circuit_breaker_rule {
    name                       = "throttled-or-failing"
    trip_duration              = "PT30S"
    accept_retry_after_enabled = true

    failure_condition {
      count             = 1
      interval_duration = "PT10S"

      status_code_range {
        min = 429
        max = 429
      }

      status_code_range {
        min = 500
        max = 503
      }
    }
  }
}

# Pool - NOT in azurerm. Priority 1 serves, priority 2 ONLY while 1 is tripped
resource "azapi_resource" "pool" {
  type      = "Microsoft.ApiManagement/service/backends@2024-05-01"
  name      = local.pool
  parent_id = azurerm_api_management.main.id

  body = {
    properties = {
      description = "Azure OpenAI - priority failover between regions"
      type        = "Pool"
      pool = {
        services = [
          for key, backend in var.backends : {
            id       = azurerm_api_management_backend.openai[key].id
            priority = backend.priority
            weight   = 1
          }
        ]
      }
    }
  }
}

# Content Safety backend: managed identity auth - NOT in azurerm & NOT in ARM schema yet (Microsoft AI-Gateway labs use it the same way)
resource "azapi_resource" "content_safety" {
  type                      = "Microsoft.ApiManagement/service/backends@2024-06-01-preview"
  name                      = "content-safety"
  parent_id                 = azurerm_api_management.main.id
  schema_validation_enabled = false

  body = {
    properties = {
      description = "Azure AI Content Safety - Prompt Shields & harm categories"
      protocol    = "http"
      url         = trimsuffix(var.content_safety.endpoint, "/")
      credentials = { managedIdentity = { resource = "https://cognitiveservices.azure.com" } }
    }
  }
}

resource "azurerm_role_assignment" "content_safety" {
  scope              = var.content_safety.id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${local.cognitive_user}"
  principal_id       = azurerm_api_management.main.identity[0].principal_id
  principal_type     = "ServicePrincipal"
}

# Azure OpenAI-compatible: SDKs work with base URL = gateway, api_key = team subscription key
resource "azurerm_api_management_api" "openai" {
  name                  = "azure-openai"
  api_management_name   = azurerm_api_management.main.name
  resource_group_name   = var.resource_group_name
  revision              = "1"
  display_name          = "Azure OpenAI"
  path                  = "openai"
  protocols             = ["https"]
  subscription_required = true

  subscription_key_parameter_names {
    header = "api-key" # Same header as Azure OpenAI SDKs
    query  = "subscription-key"
  }
}

resource "azurerm_api_management_api_operation" "openai" {
  for_each = {
    chat-completions = { display_name = "Chat completions", path = "chat/completions" }
    embeddings       = { display_name = "Embeddings", path = "embeddings" }
  }

  operation_id        = each.key
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  display_name        = each.value.display_name
  method              = "POST"
  url_template        = "/deployments/{deployment-id}/${each.value.path}"

  template_parameter {
    name     = "deployment-id"
    type     = "string"
    required = true
  }
}

resource "azurerm_api_management_api_policy" "openai" {
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  xml_content         = templatefile("${path.module}/policies/api.xml.tftpl", { pool = local.pool, metric_namespace = var.metric_namespace })

  depends_on = [azapi_resource.pool]
}

# Chat ONLY - embeddings carry documents, not user prompts; F0 quota is small
resource "azurerm_api_management_api_operation_policy" "chat_safety" {
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  operation_id        = azurerm_api_management_api_operation.openai["chat-completions"].operation_id
  xml_content         = templatefile("${path.module}/policies/safety.xml.tftpl", { backend = azapi_resource.content_safety.name, threshold = var.harm_threshold })

  depends_on = [azurerm_role_assignment.content_safety]
}

# Metrics ON (llm-emit-token-metric needs it). NO bodies - prompts never logged
resource "azurerm_api_management_api_diagnostic" "openai" {
  identifier               = "applicationinsights"
  api_name                 = azurerm_api_management_api.openai.name
  api_management_name      = azurerm_api_management.main.name
  resource_group_name      = var.resource_group_name
  api_management_logger_id = azurerm_api_management_logger.appinsights.id
  sampling_percentage      = 100
  always_log_errors        = true
  metrics_enabled          = true
  verbosity                = "information"
  log_client_ip            = false # Personal data
}

# Teams

resource "azurerm_api_management_product" "team" {
  for_each = var.teams

  product_id            = each.key
  api_management_name   = azurerm_api_management.main.name
  resource_group_name   = var.resource_group_name
  display_name          = each.value.display_name
  description           = "${each.value.tokens_per_minute} tokens/min, ${each.value.monthly_quota} tokens/month"
  subscription_required = true
  approval_required     = false
  published             = true
}

resource "azurerm_api_management_product_api" "team" {
  for_each = var.teams

  product_id          = azurerm_api_management_product.team[each.key].product_id
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
}

resource "azurerm_api_management_product_policy" "team" {
  for_each = var.teams

  product_id          = azurerm_api_management_product.team[each.key].product_id
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  xml_content = templatefile("${path.module}/policies/team.xml.tftpl", {
    team              = each.key
    tokens_per_minute = each.value.tokens_per_minute
    monthly_quota     = each.value.monthly_quota
  })
}

# Key identifies the team - revocable, NOT an Azure credential (ADR-0006)
resource "azurerm_api_management_subscription" "team" {
  for_each = var.teams

  subscription_id     = each.key
  api_management_name = azurerm_api_management.main.name
  resource_group_name = var.resource_group_name
  product_id          = azurerm_api_management_product.team[each.key].id
  display_name        = "${each.value.display_name} - default"
  state               = "active"
  allow_tracing       = false
}

# Gateway logs: caller, status, latency, backend. NOT GatewayLlmLogs - those contain prompts
resource "azurerm_monitor_diagnostic_setting" "gateway" {
  name                           = "gateway"
  target_resource_id             = azurerm_api_management.main.id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated" # Table ApiManagementGatewayLogs - typed columns for FinOps queries

  enabled_log {
    category = "GatewayLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

# Full role ID - Azure returns it with subscription prefix; short form = replace on EVERY apply
data "azurerm_subscription" "current" {}
