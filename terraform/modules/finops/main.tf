# FinOps: chargeback workbook (tokens x list price per team) & team burn rate alert
# Data: llm-emit-token-metric -> App Insights -> AppMetrics, gateway logs -> ApiManagementGatewayLogs

locals {
  workspace_id = lower(var.log_analytics_workspace_id)

  price_rows = join(",\n  ", [for name, p in var.prices : "\"${name}\", ${p.input}, ${p.cached_input}, ${p.output}"])
  quota_rows = join(",\n  ", [for name, t in var.teams : "\"${name}\", ${t.monthly_quota}"])

  usage = templatefile("${path.module}/queries/usage.kql.tftpl", { price_rows = local.price_rows })
  burn  = templatefile("${path.module}/queries/burn.kql.tftpl", { quota_rows = local.quota_rows, threshold = var.burn_threshold })

  queries = {
    tiles     = "${local.usage}\nusage\n| summarize Cost = round(sum(Cost), 4) by Team\n| order by Cost desc"
    by_team   = <<-EOT
      ${local.usage}
      let total = toscalar(usage | summarize sum(Cost));
      usage
      | summarize Prompt = sumif(Sum, Name == "Prompt Tokens"), Cached = sumif(Sum, Name == "Prompt Cached Tokens"),
          Completion = sumif(Sum, Name == "Completion Tokens"), CostUSD = round(sum(Cost), 4) by Team, Deployment
      | extend SharePct = round(100.0 * CostUSD / total, 1)
      | order by CostUSD desc
    EOT
    over_time = "${local.usage}\nusage\n| summarize CostUSD = sum(Cost) by Team, bin(TimeGenerated, {TimeRange:grain})"
    quota     = <<-EOT
      let quotas = datatable(Team: string, MonthlyQuota: real) [
        ${local.quota_rows}
      ];
      let used = AppMetrics
        | where TimeGenerated >= startofmonth(now()) and Name == "Total Tokens"
        | summarize Used = sum(Sum) by Team = tostring(Properties["Team"]);
      quotas
      | lookup kind=leftouter used on Team // Teams without calls show 0
      | project Team, Used = coalesce(Used, 0.0), MonthlyQuota, UsedPct = round(100.0 * coalesce(Used, 0.0) / MonthlyQuota, 1)
      | order by UsedPct desc
    EOT
    throttled = "ApiManagementGatewayLogs\n| where ResponseCode == 429\n| summarize Throttled = count() by Team = ProductId, bin(TimeGenerated, {TimeRange:grain})"
  }

  query_item = {
    version                  = "KqlItem/1.0"
    size                     = 0
    queryType                = 0
    resourceType             = "microsoft.operationalinsights/workspaces"
    crossComponentResources  = [local.workspace_id]
    timeContextFromParameter = "TimeRange"
  }

  usd = { unit = 0, options = { style = "currency", currency = "USD", maximumFractionDigits = 4 } }
}

resource "azurerm_application_insights_workbook" "chargeback" {
  name                = uuidv5("url", "https://github.com/thejondaw/azure-ai-gateway/finops/${var.name}") # Stable GUID
  resource_group_name = var.resource_group_name
  location            = var.location
  display_name        = "AI platform - cost by team"
  source_id           = local.workspace_id
  category            = "workbook"
  tags                = var.tags

  data_json = jsonencode({
    version             = "Notebook/1.0"
    fallbackResourceIds = [local.workspace_id]
    items = [
      {
        type = 1
        name = "header"
        content = { json = join("\n", [
          "# AI platform - cost by team",
          "Chargeback: tokens x list price (USD per 1M tokens, ADR-0005). Source: gateway token metrics - EVERY model call goes through the gateway.",
        ]) }
      },
      {
        type = 9
        name = "parameters"
        content = {
          version = "KqlParameterItem/1.0"
          style   = "pills"
          parameters = [{
            id         = "4d2f0b3e-0000-4000-8000-000000000001"
            version    = "KqlParameterItem/1.0"
            name       = "TimeRange"
            label      = "Time range"
            type       = 4
            isRequired = true
            value      = { durationMs = 2592000000 }
            typeSettings = {
              allowCustom      = true
              selectableValues = [for ms in [3600000, 86400000, 604800000, 2592000000] : { durationMs = ms }]
            }
          }]
        }
      },
      {
        type = 3
        name = "cost-tiles"
        content = merge(local.query_item, {
          title         = "Cost per team"
          query         = local.queries.tiles
          visualization = "tiles"
          tileSettings = {
            showBorder   = false
            titleContent = { columnMatch = "Team", formatter = 1 }
            leftContent  = { columnMatch = "Cost", formatter = 12, formatOptions = { palette = "auto" }, numberFormat = local.usd }
          }
        })
      },
      {
        type = 3
        name = "cost-by-team"
        content = merge(local.query_item, {
          title         = "Tokens & cost by team and model"
          query         = local.queries.by_team
          visualization = "table"
          gridSettings = {
            formatters = [
              { columnMatch = "CostUSD", formatter = 0, numberFormat = local.usd },
              { columnMatch = "SharePct", formatter = 4, formatOptions = { palette = "blue", min = 0, max = 100 } },
            ]
          }
        })
      },
      {
        type = 3
        name = "cost-over-time"
        content = merge(local.query_item, {
          title         = "Cost over time"
          query         = local.queries.over_time
          visualization = "timechart"
        })
      },
      {
        type = 3
        name = "quota"
        content = merge(local.query_item, {
          title                    = "Monthly quota used - gateway returns 429 at 100%"
          query                    = local.queries.quota
          visualization            = "table"
          timeContextFromParameter = null
          timeContext              = { durationMs = 2678400000 } # Month to date - query filters itself
          gridSettings = {
            formatters = [{ columnMatch = "UsedPct", formatter = 4, formatOptions = { palette = "greenRed", min = 0, max = 100 } }]
          }
        })
      },
      {
        type = 3
        name = "throttled"
        content = merge(local.query_item, {
          title         = "Requests rejected by token limit (429)"
          query         = local.queries.throttled
          visualization = "barchart"
        })
      },
    ]
  })
}

# Team spends faster than its monthly quota allows - warn BEFORE it gets 429
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "burn" {
  name                    = "alert-${var.name}-team-burn-rate"
  resource_group_name     = var.resource_group_name
  location                = var.location
  display_name            = "AI team burn rate"
  description             = "Team used >= ${var.burn_threshold}% of its daily share (monthly quota / 30) in last 24 h"
  scopes                  = [var.log_analytics_workspace_id]
  severity                = 2
  evaluation_frequency    = "PT1H"
  window_duration         = "P1D"
  auto_mitigation_enabled = true
  tags                    = var.tags

  criteria {
    query                   = local.burn
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0

    dimension {
      name     = "Team"
      operator = "Include"
      values   = ["*"]
    }

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [var.action_group_id]
  }
}

# Teams & finance see dashboard & its data - read ONLY
resource "azurerm_role_assignment" "workbook" {
  for_each = var.reader_principal_ids

  scope                = azurerm_application_insights_workbook.chargeback.id
  role_definition_name = "Reader"
  principal_id         = each.value
  principal_type       = "Group"
}

resource "azurerm_role_assignment" "logs" {
  for_each = var.reader_principal_ids

  scope                = var.log_analytics_workspace_id
  role_definition_name = "Log Analytics Reader"
  principal_id         = each.value
  principal_type       = "Group"
}
