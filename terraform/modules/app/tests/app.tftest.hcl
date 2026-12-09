# Tests - RAG app module (mocked Azure, "terraform test" in modules/app)

mock_provider "azapi" {}

mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000" }
  }

  mock_resource "azurerm_container_app_environment" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.App/managedEnvironments/cae" }
  }
  mock_resource "azurerm_container_app_job" {
    defaults = { identity = { principal_id = "00000000-0000-0000-0000-000000000002" } }
  }
  mock_resource "azurerm_container_app" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.App/containerApps/ca-aigw-rag"
      identity = { principal_id = "00000000-0000-0000-0000-000000000001" }
      ingress  = { fqdn = "ca-aigw-rag.example.azurecontainerapps.io" }
    }
  }
}

variables {
  name                       = "aigw"
  resource_group_name        = "rg-test"
  location                   = "eastus2"
  image                      = "ghcr.io/example/rag-app:main"
  gateway_url                = "https://apim.azure-api.net"
  team_key                   = "test-key"
  assistant_key              = "test-assistant-key"
  search_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Search/searchServices/srch"
  search_endpoint            = "https://srch.search.windows.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/log"
}

# Test - Scale to zero, key as secret, read-only search, keyless logs
run "app" {
  command = apply

  assert {
    condition     = azurerm_container_app.main.template[0].min_replicas == 0
    error_message = "Idle app must cost 0 - scale to zero."
  }

  assert {
    condition     = one([for e in azurerm_container_app.main.template[0].container[0].env : e if e.name == "TEAM_KEY"]).secret_name == "team-key"
    error_message = "Team key ONLY as Container App secret, never plain env value."
  }

  assert {
    condition     = endswith(azurerm_role_assignment.search.role_definition_id, "1407120a-92aa-4202-b7e9-c0e197c71c8f")
    error_message = "App reads index ONLY - Search Index Data Reader."
  }

  assert {
    condition     = azurerm_container_app_environment.main.logs_destination == "azure-monitor"
    error_message = "Logs via diagnostic setting - no workspace shared key."
  }

  assert {
    condition     = output.url == "https://ca-aigw-rag.example.azurecontainerapps.io"
    error_message = "URL from ingress FQDN."
  }
}

# Test - Indexer job writes index, app only reads
run "indexer" {
  command = apply

  assert {
    condition     = join(" ", azurerm_container_app_job.indexer.template[0].container[0].command) == "python indexer.py"
    error_message = "Indexer runs indexer.py from the same image."
  }

  assert {
    condition     = length(azurerm_role_assignment.indexer) == 2 && azurerm_role_assignment.indexer["index"].principal_id != azurerm_role_assignment.search.principal_id
    error_message = "Write rights ONLY for indexer identity, not for app."
  }
}

# Test - Enterprise: environment in VNet with Consumption profile
run "vnet" {
  command = plan

  variables {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-app"
  }

  assert {
    condition     = azurerm_container_app_environment.main.infrastructure_subnet_id == var.subnet_id && one(azurerm_container_app_environment.main.workload_profile).workload_profile_type == "Consumption"
    error_message = "Enterprise environment in VNet, still pay per use."
  }
}

# Test - Sign-in: employees only, no secret, health probe open
run "sign_in" {
  command = apply

  variables {
    sign_in = { client_id = "00000000-0000-0000-0000-0000000000aa", tenant_id = "00000000-0000-0000-0000-0000000000bb" }
  }

  assert {
    condition     = azapi_resource.sign_in[0].body.properties.globalValidation.unauthenticatedClientAction == "RedirectToLoginPage"
    error_message = "Anonymous users must be sent to Entra login."
  }

  assert {
    condition     = !can(azapi_resource.sign_in[0].body.properties.identityProviders.azureActiveDirectory.registration.clientSecretSettingName)
    error_message = "NO client secret - ID token flow."
  }

  assert {
    condition     = azapi_resource.sign_in[0].body.properties.globalValidation.excludedPaths == ["/healthz"]
    error_message = "ONLY health probe without sign-in."
  }
}

# Test - Image ONLY from GHCR
run "image_registry" {
  command = plan

  variables {
    image = "docker.io/library/nginx:latest"
  }

  expect_failures = [var.image]
}
