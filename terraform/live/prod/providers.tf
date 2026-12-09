provider "azurerm" {
  features {
    cognitive_account {
      purge_soft_delete_on_destroy = false # Purge can take 30+ min - scripts/infrastructure.sh starts it async (ADR-0008)
    }
    api_management {
      purge_soft_delete_on_destroy = false # Same - script purges, no polling
      recover_soft_deleted         = false
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none" # Registered by bootstrap
  storage_use_azuread             = true   # Shared keys disabled by Policy
}

provider "azapi" {
  subscription_id = var.subscription_id
}
