# TFLint - Terraform linter

config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "azurerm" {
  enabled = true
  # renovate: datasource=github-releases depName=terraform-linters/tflint-ruleset-azurerm
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# Ephemeral environment - destroyed nightly by design (ADR-0008)
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}
