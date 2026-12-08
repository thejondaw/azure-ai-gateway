# Tests - FinOps module (mocked Azure, "terraform test" in modules/finops)

mock_provider "azurerm" {
  mock_resource "azurerm_application_insights_workbook" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/workbooks/00000000-0000-0000-0000-000000000002" }
  }
}

variables {
  name                       = "aigw"
  resource_group_name        = "rg-test"
  location                   = "eastus2"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
  action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
  teams = {
    claims       = { display_name = "Claims", tokens_per_minute = 20000, monthly_quota = 2000000 }
    underwriting = { display_name = "Underwriting", tokens_per_minute = 500, monthly_quota = 100000 }
  }
  prices = {
    "gpt-4.1-mini" = { input = 0.4, cached_input = 0.1, output = 1.6 }
  }
  reader_principal_ids = { claims = "00000000-0000-0000-0000-000000000011", finance = "00000000-0000-0000-0000-000000000012" }
}

# Test - Prices & quotas from variables, no trailing comma in KQL datatable
run "queries" {
  command = plan

  assert {
    condition     = strcontains(local.usage, "\"gpt-4.1-mini\", 0.4, 0.1, 1.6\n];")
    error_message = "Prices must be rendered into datatable without trailing comma."
  }

  assert {
    condition     = strcontains(local.burn, "\"underwriting\", 100000\n];") && strcontains(local.burn, "BurnPct >= 80")
    error_message = "Quotas & threshold must be rendered into burn query."
  }
}

# Test - Workbook has all sections, every query on the workspace
run "workbook" {
  command = plan

  assert {
    condition = [for item in jsondecode(azurerm_application_insights_workbook.chargeback.data_json).items : item.name] == [
      "header", "parameters", "cost-tiles", "cost-by-team", "cost-over-time", "quota", "throttled",
    ]
    error_message = "Workbook sections changed - update test & README."
  }

  assert {
    condition = alltrue([
      for item in jsondecode(azurerm_application_insights_workbook.chargeback.data_json).items :
      item.content.crossComponentResources == [lower(var.log_analytics_workspace_id)] if item.type == 3
    ])
    error_message = "Every query must target the workspace."
  }
}

# Test - Alert per team, readers get read ONLY
run "alert_and_access" {
  command = plan

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.burn.criteria[0].dimension[0].name == "Team"
    error_message = "Burn alert must fire per team."
  }

  assert {
    condition     = alltrue([for a in azurerm_role_assignment.logs : a.role_definition_name == "Log Analytics Reader"]) && length(azurerm_role_assignment.workbook) == 2
    error_message = "Readers get read-only access to workbook & data."
  }
}
