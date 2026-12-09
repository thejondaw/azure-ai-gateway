# Global layer: CI identities, RBAC, logs & metrics, budget, Policy. NEVER destroyed, ~$0
# Applied ONLY by make bootstrap (Owner) - CI can't change its own permissions

locals {
  subscription_scope = "/subscriptions/${var.subscription_id}"
  name               = "aigw"

  # Roles CI may grant to platform identities in prod - NOTHING else (ABAC below)
  grantable_roles = {
    openai_user        = "5e0bd9bd-7b93-4f28-af87-19fc36ad61bd" # Cognitive Services OpenAI User - APIM -> models
    cognitive_user     = "a97b65f3-24c7-4388-baec-2e87135dc908" # Cognitive Services User - APIM -> Content Safety
    search_reader      = "1407120a-92aa-4202-b7e9-c0e197c71c8f" # Search Index Data Reader - app
    search_contributor = "8ebe5a00-799e-43f5-93ac-243d3dce84a7" # Search Index Data Contributor - indexer
    search_service     = "7ca78c08-252a-4471-8644-bb5ff32d4ba0" # Search Service Contributor - index management
    blob_reader        = "2a2b9908-6ea1-4ae2-8e65-a410df84e7d1" # Storage Blob Data Reader - search indexer
    blob_contributor   = "ba92f5b4-2d11-453d-a403-e96b0029c9fe" # Storage Blob Data Contributor - document upload
    metrics_publisher  = "3913510d-42f4-4e42-8a64-420c390055eb" # Monitoring Metrics Publisher - APIM -> App Insights
  }

  tags = { project = "azure-ai-gateway", cost-center = "platform", managed-by = "terraform" }
}

resource "azurerm_resource_group" "global" {
  name     = "rg-${local.name}-global"
  location = var.location
  tags     = merge(local.tags, { layer = "global" })
}

# Empty RG persists - CI rights scoped to it, NOT to subscription
resource "azurerm_resource_group" "prod" {
  name     = "rg-${local.name}-prod"
  location = var.location
  tags     = merge(local.tags, { layer = "prod", environment = "prod" })
}

# CI identities: GitHub OIDC -> managed identity. NO client secret, NO app registration
# plan - read-only, pull requests. deploy - apply & destroy, environment prod (main ONLY)

resource "azurerm_user_assigned_identity" "github" {
  for_each = toset(["plan", "deploy"])

  name                = "id-${local.name}-github-${each.key}"
  location            = var.location
  resource_group_name = azurerm_resource_group.global.name
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "github" {
  for_each = {
    plan   = "pull_request"
    deploy = "environment:prod"
  }

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github[each.key].id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "${var.github_oidc_subject_prefix}:${each.value}"
}

resource "azurerm_role_assignment" "github" {
  for_each = {
    deploy_prod   = { id = "deploy", scope = azurerm_resource_group.prod.id, role = "Contributor" }
    deploy_global = { id = "deploy", scope = azurerm_resource_group.global.id, role = "Reader" }
    deploy_logs   = { id = "deploy", scope = azurerm_log_analytics_workspace.main.id, role = "Log Analytics Contributor" } # Diagnostic settings
    deploy_purge  = { id = "deploy", scope = local.subscription_scope, role = azurerm_role_definition.purge.name }
    deploy_state  = { id = "deploy", scope = "${var.state_storage_account_id}/blobServices/default/containers/tfstate", role = "Storage Blob Data Contributor" }
    deploy_index  = { id = "deploy", scope = azurerm_search_service.main.id, role = "Search Index Data Contributor" } # CI fills RAG index after apply
    deploy_schema = { id = "deploy", scope = azurerm_search_service.main.id, role = "Search Service Contributor" }
    plan_prod     = { id = "plan", scope = azurerm_resource_group.prod.id, role = "Reader" }
    plan_global   = { id = "plan", scope = azurerm_resource_group.global.id, role = "Reader" }
    plan_state    = { id = "plan", scope = "${var.state_storage_account_id}/blobServices/default/containers/tfstate", role = "Storage Blob Data Reader" } # plan -lock=false
  }

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.github[each.value.id].principal_id
  principal_type       = "ServicePrincipal"
}

# Soft-deleted APIM & Cognitive Services keep names & model quota - CI purges ONLY them (ADR-0008)
resource "azurerm_role_definition" "purge" {
  name        = "AI platform purge (${local.name})"
  scope       = local.subscription_scope
  description = "Purge soft-deleted API Management & Cognitive Services after nightly destroy"

  permissions {
    actions = [
      "Microsoft.ApiManagement/deletedservices/read",
      "Microsoft.ApiManagement/locations/deletedservices/read",
      "Microsoft.ApiManagement/locations/deletedservices/delete",
      "Microsoft.ApiManagement/locations/operationResults/read", # Poll purge - without it purge succeeds, apply FAILS
      "Microsoft.ApiManagement/locations/operationsStatuses/read",
      "Microsoft.CognitiveServices/deletedAccounts/read",
      "Microsoft.CognitiveServices/locations/resourceGroups/deletedAccounts/read",
      "Microsoft.CognitiveServices/locations/resourceGroups/deletedAccounts/delete",
      "Microsoft.CognitiveServices/locations/operationresults/read",
    ]
  }

  assignable_scopes = [local.subscription_scope]
}

# CI may grant ONLY local.grantable_roles - can't escalate itself
resource "azurerm_role_assignment" "github_rbac" {
  for_each = {
    prod    = azurerm_resource_group.prod.id
    metrics = azurerm_application_insights.main.id        # APIM token metrics, managed identity
    search  = azurerm_search_service.main.id              # RAG app reads index with managed identity
    safety  = azurerm_cognitive_account.content_safety.id # Gateway calls Content Safety with managed identity
  }

  scope                = each.value
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github["deploy"].principal_id
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'}))
      OR
      (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", values(local.grantable_roles))}})
    )
    AND
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}))
      OR
      (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${join(", ", values(local.grantable_roles))}})
    )
  EOT
}

# Logs & token metrics survive nightly destroy - audit trail & chargeback history (ADR-0005)

resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-${local.name}"
  location            = var.location
  resource_group_name = azurerm_resource_group.global.name
  sku                 = "PerGB2018"
  retention_in_days   = 30   # Free up to 31
  daily_quota_gb      = 0.16 # ~5 GB/month free allowance
  tags                = local.tags
}

resource "azurerm_application_insights" "main" {
  name                         = "appi-${local.name}"
  location                     = var.location
  resource_group_name          = azurerm_resource_group.global.name
  workspace_id                 = azurerm_log_analytics_workspace.main.id
  application_type             = "other"
  local_authentication_enabled = false # Ingestion with Entra ID ONLY - NO instrumentation key
  tags                         = local.tags
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-log"
  target_resource_id         = local.subscription_scope
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  # Administrative = who changed RBAC, deployed which model, deleted what. Policy = denied requests
  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "Policy", "Alert", "ServiceHealth"]
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_action_group" "alerts" {
  name                = "ag-${local.name}-alerts"
  resource_group_name = azurerm_resource_group.global.name
  short_name          = "aigw"
  tags                = local.tags

  dynamic "email_receiver" {
    for_each = var.alert_email == "" ? [] : [var.alert_email]
    content {
      name                    = "email"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-${local.name}"
  subscription_id = local.subscription_scope
  amount          = var.monthly_budget
  time_grain      = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp())
  }

  dynamic "notification" {
    for_each = {
      actual_50      = { threshold = 50, type = "Actual" }
      actual_80      = { threshold = 80, type = "Actual" }
      actual_100     = { threshold = 100, type = "Actual" }
      forecasted_100 = { threshold = 100, type = "Forecasted" }
    }
    content {
      operator       = "GreaterThanOrEqualTo"
      threshold      = notification.value.threshold
      threshold_type = notification.value.type
      contact_groups = [azurerm_monitor_action_group.alerts.id]
    }
  }

  lifecycle {
    ignore_changes = [time_period] # Start date fixed at creation
  }
}

# Policy as code - guardrails, NOT documentation (ADR-0009)
module "governance" {
  source = "../../modules/governance"

  name                    = local.name
  scopes                  = { prod = azurerm_resource_group.prod.id, global = azurerm_resource_group.global.id }
  location                = var.location
  allowed_locations       = var.allowed_locations
  allowed_models          = var.allowed_models
  allowed_deployment_skus = var.allowed_deployment_skus
}

# FinOps (ADR-0005): persistent - cost history survives nightly destroy of prod

locals {
  teams = yamldecode(file("${path.root}/../../../config/teams.yaml"))
}

data "azuread_client_config" "current" {}

# Team groups: members see dashboard & data. finance: chargeback for all teams
resource "azuread_group" "finops" {
  for_each = merge({ for team, t in local.teams : team => "${t.display_name} - AI usage readers" }, { finance = "Finance - AI chargeback" })

  display_name     = "grp-${local.name}-${each.key}"
  description      = each.value
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
}

module "finops" {
  source = "../../modules/finops"

  name                       = local.name
  resource_group_name        = azurerm_resource_group.global.name
  location                   = var.location
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  action_group_id            = azurerm_monitor_action_group.alerts.id
  teams                      = local.teams
  prices                     = var.token_prices
  reader_principal_ids       = { for key, group in azuread_group.finops : key => group.object_id }
  tags                       = local.tags
}

# RAG search: Free tier - ONE per subscription, kept between sessions (ADR-0005). Index filled by make rag-data

resource "azurerm_search_service" "main" {
  #checkov:skip=CKV_AZURE_124:Free tier has no private endpoint - enterprise mode uses Basic
  #checkov:skip=CKV_AZURE_207:Free tier has no managed identity - index filled by make rag-data, no indexers
  #checkov:skip=CKV_AZURE_208:SLA needs 3 replicas - demo, cost (ADR-0005)
  #checkov:skip=CKV_AZURE_209:SLA needs 2 replicas - demo, cost (ADR-0005)
  name                          = "srch-${local.name}-${substr(sha1(var.subscription_id), 0, 6)}" # Globally unique
  resource_group_name           = azurerm_resource_group.global.name
  location                      = var.search_location
  sku                           = "free"
  local_authentication_enabled  = false # Entra ID ONLY - Policy denies keys
  public_network_access_enabled = true  # Free has no private endpoint; enterprise mode uses Basic (stage 7)
  tags                          = local.tags
}

# You (make rag-data): create index & upload documents
resource "azurerm_role_assignment" "search_admin" {
  for_each = toset(["Search Service Contributor", "Search Index Data Contributor"])

  scope                = azurerm_search_service.main.id
  role_definition_name = each.value
  principal_id         = data.azuread_client_config.current.object_id
}

# Content Safety: Prompt Shields & harm categories for gateway. F0 - ONE per subscription, 5K records/month, kept between sessions

resource "azurerm_cognitive_account" "content_safety" {
  #checkov:skip=CKV_AZURE_134:Gateway in lite mode calls it over public endpoint; Entra ID ONLY, keys disabled
  name                          = "cs-${local.name}-${substr(sha1(var.subscription_id), 0, 6)}"
  resource_group_name           = azurerm_resource_group.global.name
  location                      = var.location
  kind                          = "ContentSafety"
  sku_name                      = "F0"
  custom_subdomain_name         = "cs-${local.name}-${substr(sha1(var.subscription_id), 0, 6)}" # Entra ID auth needs it
  local_auth_enabled            = false
  public_network_access_enabled = true
  tags                          = local.tags

  identity {
    type = "SystemAssigned"
  }
}

# Assistant sign-in (Entra ID): ONLY tenant users. NO client secret - ID token (implicit) for browser, access tokens for CI evals

locals {
  azure_cli   = "04b07795-8ddb-461a-bbee-02f9e1bf7b46" # make evals - your az login gets token for the app
  graph_owned = "18a4783c-866b-4cc7-a460-3d5e5662c884" # Application.ReadWrite.OwnedBy
  scope_id    = "29fd4981-8c20-47e5-b5ad-93e091825304" # Stable ID of user_impersonation scope
}

resource "azuread_application" "assistant" {
  display_name     = "AI assistant (${local.name})"
  sign_in_audience = "AzureADMyOrg" # Single tenant = employees only
  owners           = [data.azuread_client_config.current.object_id, azurerm_user_assigned_identity.github["deploy"].principal_id]

  api {
    requested_access_token_version = 2

    oauth2_permission_scope {
      id                         = local.scope_id
      value                      = "user_impersonation"
      type                       = "User"
      admin_consent_display_name = "Use AI assistant"
      admin_consent_description  = "Call the company AI assistant"
      enabled                    = true
    }
  }

  web {
    implicit_grant {
      id_token_issuance_enabled = true # Easy Auth without client secret
    }
  }

  # Redirect URI = app URL, changes every apply - CI sets it (ansible/app-auth.yml)
  lifecycle {
    ignore_changes = [web[0].redirect_uris]
  }
}

resource "azuread_application_identifier_uri" "assistant" {
  application_id = azuread_application.assistant.id
  identifier_uri = "api://${azuread_application.assistant.client_id}"
}

resource "azuread_application_pre_authorized" "azure_cli" {
  application_id       = azuread_application.assistant.id
  authorized_client_id = local.azure_cli
  permission_ids       = [local.scope_id]
}

resource "azuread_service_principal" "assistant" {
  client_id = azuread_application.assistant.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

# CI updates redirect URI of apps IT OWNS - nothing else in Entra
data "azuread_service_principal" "graph" {
  client_id = "00000003-0000-0000-c000-000000000000"
}

resource "azuread_app_role_assignment" "deploy_owned_apps" {
  app_role_id         = local.graph_owned
  principal_object_id = azurerm_user_assigned_identity.github["deploy"].principal_id
  resource_object_id  = data.azuread_service_principal.graph.object_id
}
