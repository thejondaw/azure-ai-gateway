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
  public_network_access_enabled = local.lite # enterprise: private endpoints, stage 7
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
  tags                                   = local.tags

  backends = {
    for key, account in module.openai : key => {
      endpoint   = account.endpoint
      account_id = account.id
      priority   = key == "primary" ? 1 : 2
    }
  }
}
