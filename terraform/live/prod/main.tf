# Prod environment: ephemeral, applied & destroyed by Infrastructure workflow
# Resource group, CI rights & Policy live in global layer

locals {
  name = "aigw"

  # network-mode drives Policy "private in enterprise" (ADR-0004)
  tags = { project = "azure-ai-gateway", cost-center = "platform", environment = "prod", network-mode = var.network_mode, managed-by = "terraform" }
}

data "azurerm_resource_group" "prod" {
  name = "rg-${local.name}-prod"
}
