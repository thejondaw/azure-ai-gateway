# Prod environment: ephemeral, applied & destroyed by Infrastructure workflow
# Resource group, CI rights & Policy live in global layer

locals {
  name = "aigw"
  lite = var.network_mode == "lite"

  # network-mode drives Policy "private in enterprise" (ADR-0004)
  tags = { project = "azure-ai-gateway", cost-center = "platform", environment = "prod", network-mode = var.network_mode, managed-by = "terraform" }

  regions = { primary = var.location, failover = var.failover_location }
  teams   = yamldecode(file("${path.root}/../../../config/teams.yaml"))
}

data "azurerm_client_config" "current" {}

data "azurerm_resource_group" "prod" {
  name = "rg-${local.name}-prod"
}

data "azurerm_log_analytics_workspace" "main" {
  name                = "log-${local.name}"
  resource_group_name = "rg-${local.name}-global"
}

data "azurerm_application_insights" "main" {
  name                = "appi-${local.name}"
  resource_group_name = "rg-${local.name}-global"
}

data "azurerm_search_service" "main" {
  name                = "srch-${local.name}-${substr(sha1(var.subscription_id), 0, 6)}"
  resource_group_name = "rg-${local.name}-global"
}

data "azurerm_cognitive_account" "content_safety" {
  name                = "cs-${local.name}-${substr(sha1(var.subscription_id), 0, 6)}"
  resource_group_name = "rg-${local.name}-global"
}

# Search & Content Safety: lite - free tiers in global layer (public, Entra ID ONLY), enterprise - own private ones here
locals {
  search = local.lite ? { id = data.azurerm_search_service.main.id, name = data.azurerm_search_service.main.name } : { id = azurerm_search_service.private[0].id, name = azurerm_search_service.private[0].name }
  safety = local.lite ? { id = data.azurerm_cognitive_account.content_safety.id, endpoint = data.azurerm_cognitive_account.content_safety.endpoint } : { id = azurerm_cognitive_account.safety_private[0].id, endpoint = azurerm_cognitive_account.safety_private[0].endpoint }
}

# New suffix every apply - soft-deleted APIM & OpenAI names never clash (ADR-0008)
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

module "openai" {
  source   = "../../modules/openai"
  for_each = local.regions

  name                          = "${local.name}-${each.value}-${random_string.suffix.result}"
  resource_group_name           = data.azurerm_resource_group.prod.name
  location                      = each.value
  public_network_access_enabled = local.lite # enterprise: private endpoints ONLY
  deployments                   = var.deployments
  log_analytics_workspace_id    = data.azurerm_log_analytics_workspace.main.id
  tags                          = local.tags
}

module "gateway" {
  source = "../../modules/gateway"

  name                                   = "apim-${local.name}-${random_string.suffix.result}"
  resource_group_name                    = data.azurerm_resource_group.prod.name
  location                               = var.location
  sku_name                               = local.lite ? "BasicV2_1" : "StandardV2_1" # ADR-0003
  application_insights_id                = data.azurerm_application_insights.main.id
  application_insights_connection_string = data.azurerm_application_insights.main.connection_string
  log_analytics_workspace_id             = data.azurerm_log_analytics_workspace.main.id
  teams                                  = local.teams
  content_safety                         = { id = local.safety.id, endpoint = local.safety.endpoint }
  subnet_id                              = local.lite ? null : module.network[0].subnet_ids["apim"]
  tags                                   = local.tags

  backends = {
    for key, account in module.openai : key => {
      endpoint   = account.endpoint
      account_id = account.id
      priority   = key == "primary" ? 1 : 2
    }
  }
}

module "app" {
  source = "../../modules/app"

  name                       = local.name
  resource_group_name        = data.azurerm_resource_group.prod.name
  location                   = var.location
  image                      = var.app_image
  gateway_url                = module.gateway.gateway_url
  team_key                   = module.gateway.team_keys[var.app_team]
  assistant_key              = module.gateway.team_keys["assistant"]
  sign_in                    = { client_id = var.assistant_client_id, tenant_id = data.azurerm_client_config.current.tenant_id }
  search_id                  = local.search.id
  search_endpoint            = "https://${local.search.name}.search.windows.net"
  subnet_id                  = local.lite ? null : module.network[0].subnet_ids["app"]
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  tags                       = local.tags

  env = {
    SEARCH_INDEX     = "insurance-docs"
    CHAT_DEPLOYMENT  = "gpt-4.1-mini"
    EMBED_DEPLOYMENT = "text-embedding-3-small"
  }
}

# Enterprise (ADR-0004): VNet, private endpoints, public access OFF - Policy denies otherwise (tag network-mode)

module "network" {
  source = "../../modules/network"
  count  = local.lite ? 0 : 1

  name                = local.name
  resource_group_name = data.azurerm_resource_group.prod.name
  location            = var.location
  tags                = local.tags

  private_endpoints = merge(
    { for key, account in module.openai : "openai-${key}" => { resource_id = account.id, subresource = "account", zone = "openai" } },
    {
      safety = { resource_id = local.safety.id, subresource = "account", zone = "cognitive" }
      search = { resource_id = local.search.id, subresource = "searchService", zone = "search" }
    },
  )
}

# Free tiers have no private endpoint -> Basic & S0, ephemeral
resource "azurerm_search_service" "private" {
  #checkov:skip=CKV_AZURE_208:SLA needs 3 replicas - demo, cost (ADR-0005)
  #checkov:skip=CKV_AZURE_209:SLA needs 2 replicas - demo, cost (ADR-0005)
  count = local.lite ? 0 : 1

  name                          = "srch-${local.name}-${random_string.suffix.result}"
  resource_group_name           = data.azurerm_resource_group.prod.name
  location                      = var.location
  sku                           = "basic"
  local_authentication_enabled  = false
  public_network_access_enabled = false
  tags                          = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cognitive_account" "safety_private" {
  #checkov:skip=CKV2_AZURE_22:Customer-managed key - cost (ADR-0005)
  count = local.lite ? 0 : 1

  name                          = "cs-${local.name}-${random_string.suffix.result}"
  resource_group_name           = data.azurerm_resource_group.prod.name
  location                      = var.location
  kind                          = "ContentSafety"
  sku_name                      = "S0" # Pay per use: 0.38 USD / 1K text records
  custom_subdomain_name         = "cs-${local.name}-${random_string.suffix.result}"
  local_auth_enabled            = false
  public_network_access_enabled = false
  tags                          = local.tags

  network_acls {
    default_action = "Deny"
  }

  identity {
    type = "SystemAssigned"
  }
}
