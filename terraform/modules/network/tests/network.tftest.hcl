# Tests - enterprise network module (mocked Azure, "terraform test" in modules/network)

mock_provider "azurerm" {
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/privateDnsZones/zone" }
  }
}

variables {
  name                = "aigw"
  resource_group_name = "rg-test"
  location            = "eastus2"
  private_endpoints = {
    openai-primary = { resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/a", subresource = "account", zone = "openai" }
    search         = { resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Search/searchServices/s", subresource = "searchService", zone = "search" }
  }
}

# Test - Subnets meet APIM v2 & Container Apps requirements
run "subnets" {
  command = plan

  assert {
    condition     = azurerm_subnet.main["apim"].delegation[0].service_delegation[0].name == "Microsoft.Web/serverFarms" && azurerm_subnet.main["apim"].address_prefixes[0] == "10.20.0.0/27"
    error_message = "APIM v2 integration: /27, delegated to Microsoft.Web/serverFarms."
  }

  assert {
    condition     = azurerm_subnet.main["app"].delegation[0].service_delegation[0].name == "Microsoft.App/environments"
    error_message = "Container Apps workload profiles: delegated to Microsoft.App/environments."
  }

  assert {
    condition     = length(azurerm_subnet.main["pe"].delegation) == 0
    error_message = "Private endpoint subnet - no delegation."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.main) == 3
    error_message = "NSG on every subnet."
  }
}

# Test - Private endpoints registered in matching private DNS zone
run "private_endpoints" {
  command = apply

  assert {
    condition     = one(azurerm_private_endpoint.main["search"].private_dns_zone_group[0].private_dns_zone_ids) == azurerm_private_dns_zone.main["search"].id
    error_message = "Private endpoint must register in its private DNS zone."
  }

  assert {
    condition     = length(azurerm_private_dns_zone_virtual_network_link.main) == 3
    error_message = "Every zone linked to VNet."
  }
}

# Test - Unknown zone rejected
run "bad_zone" {
  command = plan

  variables {
    private_endpoints = { x = { resource_id = "id", subresource = "blob", zone = "storage" } }
  }

  expect_failures = [var.private_endpoints]
}
