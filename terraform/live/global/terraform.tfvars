# Subscription, OIDC subject, state account, email - from make bootstrap (TF_VAR_*), NOT in Git
location          = "eastus2"
allowed_locations = ["eastus2", "westus3"] # Primary + failover (ADR-0002)
monthly_budget    = 20

# Azure OpenAI list prices, Global deployment, USD per 1M tokens (ADR-0002). Update on price change
token_prices = {
  "gpt-4.1-mini"           = { input = 0.40, cached_input = 0.10, output = 1.60 }
  "text-embedding-3-small" = { input = 0.02, cached_input = 0.02, output = 0 }
}

search_location = "westus3" # eastus2: InsufficientResourcesAvailable for new Search services
