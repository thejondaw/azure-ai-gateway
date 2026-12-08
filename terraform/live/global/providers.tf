provider "azurerm" {
  features {
    log_analytics_workspace {
      permanently_delete_on_destroy = true # Same name re-creatable at once
    }
    resource_group {
      prevent_deletion_if_contains_resources = false # Azure adds Smart Detection action group
    }
  }
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none" # Registered by bootstrap
}

# Entra groups - applied by make bootstrap with admin rights, NOT by CI
provider "azuread" {}
