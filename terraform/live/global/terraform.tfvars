# Subscription, OIDC subject, state account, email - from make bootstrap (TF_VAR_*), NOT in Git
location          = "eastus2"
allowed_locations = ["eastus2", "westus3"] # Primary + failover (ADR-0002)
monthly_budget    = 20
