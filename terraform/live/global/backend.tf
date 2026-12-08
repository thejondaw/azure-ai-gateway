terraform {
  # Storage account NOT in Git - init -backend-config (make bootstrap)
  backend "azurerm" {
    resource_group_name = "rg-aigw-tfstate"
    container_name      = "tfstate"
    key                 = "global.tfstate"
    use_azuread_auth    = true # Shared keys disabled on state account
  }
}
