# Tests - gateway module (mocked Azure, "terraform test" in modules/gateway)

mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000" }
  }

  mock_resource "azurerm_api_management" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ApiManagement/service/apim-test"
      identity = { principal_id = "00000000-0000-0000-0000-000000000001" }
    }
  }
  mock_resource "azurerm_api_management_product" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ApiManagement/service/apim-test/products/team" }
  }

  mock_resource "azurerm_api_management_logger" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ApiManagement/service/apim-test/loggers/appinsights" }
  }

  mock_resource "azurerm_api_management_backend" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ApiManagement/service/apim-test/backends/openai" }
  }

  mock_resource "azurerm_api_management_api_operation" {
    defaults = { operation_id = "chat-completions" }
  }

  mock_resource "azurerm_api_management_api" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.ApiManagement/service/apim-test/apis/azure-openai" }
  }
}

mock_provider "azapi" {}

variables {
  name                                   = "apim-aigw-test"
  resource_group_name                    = "rg-test"
  location                               = "eastus2"
  application_insights_id                = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/components/appi"
  application_insights_connection_string = "InstrumentationKey=00000000-0000-0000-0000-000000000000"
  log_analytics_workspace_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
  backends = {
    primary  = { endpoint = "https://aigw-eastus2.openai.azure.com/", account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/a", priority = 1 }
    failover = { endpoint = "https://aigw-westus3.openai.azure.com/", account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/b", priority = 2 }
  }
  teams = {
    claims       = { display_name = "Claims", tokens_per_minute = 20000, monthly_quota = 2000000 }
    underwriting = { display_name = "Underwriting", tokens_per_minute = 500, monthly_quota = 100000 }
  }
  content_safety = {
    id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/cs"
    endpoint = "https://cs.cognitiveservices.azure.com/"
  }
}

# Test - Gateway reaches models with identity, failover pool, token metrics
run "api" {
  command = apply

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.openai.xml_content, "<authentication-managed-identity resource=\"https://cognitiveservices.azure.com\" />")
    error_message = "Gateway must call models with managed identity - NO keys."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.openai.xml_content, "<set-backend-service backend-id=\"openai-pool\" />")
    error_message = "Requests must go through the failover pool."
  }

  assert {
    condition     = strcontains(azurerm_api_management_api_policy.openai.xml_content, "<llm-emit-token-metric")
    error_message = "Token metrics are the base of chargeback."
  }

  assert {
    condition     = join(",", sort([for s in azapi_resource.pool.body.properties.pool.services : tostring(s.priority)])) == "1,2"
    error_message = "Pool must contain primary (1) & failover (2)."
  }

  assert {
    condition     = length(azurerm_role_assignment.openai) == 2
    error_message = "Gateway identity needs access to every model account."
  }
}

# Test - Every team: product, subscription, own limit
run "teams" {
  command = apply

  assert {
    condition     = length(azurerm_api_management_subscription.team) == 2 && length(azurerm_api_management_product_policy.team) == 2
    error_message = "Every team needs product, policy & subscription."
  }

  assert {
    condition     = strcontains(azurerm_api_management_product_policy.team["underwriting"].xml_content, "tokens-per-minute=\"500\"")
    error_message = "Team limit must come from variable."
  }

  assert {
    condition     = strcontains(azurerm_api_management_product_policy.team["claims"].xml_content, "token-quota=\"2000000\" token-quota-period=\"Monthly\"")
    error_message = "Monthly quota must come from variable."
  }
}

# Test - Chat prompts checked by Content Safety with managed identity
run "safety" {
  command = apply

  assert {
    condition     = strcontains(azurerm_api_management_api_operation_policy.chat_safety.xml_content, "<llm-content-safety backend-id=\"content-safety\" shield-prompt=\"true\">")
    error_message = "Chat must go through Prompt Shields."
  }

  assert {
    condition     = length(regexall("threshold=\"4\"", azurerm_api_management_api_operation_policy.chat_safety.xml_content)) == 4
    error_message = "All 4 harm categories with threshold from variable."
  }

  assert {
    condition     = azapi_resource.content_safety.body.properties.credentials.managedIdentity.resource == "https://cognitiveservices.azure.com"
    error_message = "Content Safety backend must use managed identity - NO keys."
  }
}

# Test - Threshold range
run "harm_threshold" {
  command = plan

  variables {
    harm_threshold = 8
  }

  expect_failures = [var.harm_threshold]
}

# Test - Logs WITHOUT personal data
run "privacy" {
  command = apply

  assert {
    condition     = azurerm_api_management_api_diagnostic.openai.metrics_enabled && !azurerm_api_management_api_diagnostic.openai.log_client_ip
    error_message = "Metrics ON, client IP OFF."
  }

  assert {
    condition     = [for log in azurerm_monitor_diagnostic_setting.gateway.enabled_log : log.category] == ["GatewayLogs"]
    error_message = "ONLY GatewayLogs - GatewayLlmLogs contain prompts."
  }
}

# Test - Enterprise: Standard v2 integrated into VNet
run "vnet" {
  command = plan

  variables {
    sku_name  = "StandardV2_1"
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-apim"
  }

  assert {
    condition     = azurerm_api_management.main.virtual_network_type == "External" && azurerm_api_management.main.virtual_network_configuration[0].subnet_id == var.subnet_id
    error_message = "Enterprise gateway must reach models through VNet."
  }
}

# Test - Basic v2 can't join VNet
run "vnet_basic" {
  command = plan

  variables {
    sku_name  = "BasicV2_1"
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-apim"
  }

  expect_failures = [azurerm_api_management.main]
}

# Test - Classic tiers rejected
run "classic_tier" {
  command = plan

  variables {
    sku_name = "Developer_1"
  }

  expect_failures = [var.sku_name]
}
