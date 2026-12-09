# Enterprise network (ADR-0004): gateway & app inside VNet, models / search / safety ONLY via private endpoints
# Inbound stays public: gateway is the front door (team key), app - demo UI

locals {
  zones = {
    openai    = "privatelink.openai.azure.com"
    cognitive = "privatelink.cognitiveservices.azure.com"
    search    = "privatelink.search.windows.net"
  }

  # /27 each - minimum for APIM v2 integration & Container Apps workload profiles
  subnets = {
    apim = { cidr = cidrsubnet(var.address_space, 3, 0), delegation = "Microsoft.Web/serverFarms" }
    app  = { cidr = cidrsubnet(var.address_space, 3, 1), delegation = "Microsoft.App/environments" }
    pe   = { cidr = cidrsubnet(var.address_space, 3, 2), delegation = null }
  }
}

resource "azurerm_virtual_network" "main" {
  name                = "vnet-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "main" {
  for_each = local.subnets

  name                              = "snet-${each.key}"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.main.name
  address_prefixes                  = [each.value.cidr]
  private_endpoint_network_policies = each.key == "pe" ? "Enabled" : "Disabled" # NSG applies to private endpoints too

  dynamic "delegation" {
    for_each = each.value.delegation == null ? [] : [each.value.delegation]
    content {
      name = "delegation"
      service_delegation {
        name = delegation.value
      }
    }
  }
}

# NSG on EVERY subnet (APIM v2 integration requires it). Default rules: VNet <-> VNet, outbound Internet
resource "azurerm_network_security_group" "main" {
  for_each = local.subnets

  name                = "nsg-${var.name}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_network_security_rule" "apim_keyvault" {
  name                        = "allow-keyvault-out"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.main["apim"].name
  priority                    = 100
  direction                   = "Outbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_address_prefix       = "VirtualNetwork"
  source_port_range           = "*"
  destination_address_prefix  = "AzureKeyVault"
  destination_port_range      = "443"
}

resource "azurerm_subnet_network_security_group_association" "main" {
  for_each = local.subnets

  subnet_id                 = azurerm_subnet.main[each.key].id
  network_security_group_id = azurerm_network_security_group.main[each.key].id
}

# Private DNS: <name>.openai.azure.com -> private IP inside VNet, public IP outside (denied)
resource "azurerm_private_dns_zone" "main" {
  for_each = local.zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "main" {
  for_each = local.zones

  name                = "link-${each.key}"
  private_dns_zone_id = azurerm_private_dns_zone.main[each.key].id
  virtual_network_id  = azurerm_virtual_network.main.id
  tags                = var.tags
}

resource "azurerm_private_endpoint" "main" {
  for_each = var.private_endpoints

  name                = "pe-${var.name}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = azurerm_subnet.main["pe"].id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${each.key}"
    private_connection_resource_id = each.value.resource_id
    subresource_names              = [each.value.subresource]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.main[each.value.zone].id]
  }

  depends_on = [azurerm_subnet_network_security_group_association.main]
}
