# Subscription & network_mode - from Infrastructure workflow (TF_VAR_*, -var), NOT here
location          = "eastus2"
failover_location = "westus3"

deployments = {
  "gpt-4.1-mini" = { model = "gpt-4.1-mini", version = "2025-04-14", capacity = 50 } # 50K TPM of 200K quota
}

# Insurance company teams. underwriting - small limit, hits 429 in demo
teams = {
  claims       = { display_name = "Claims processing", tokens_per_minute = 20000, monthly_quota = 2000000 }
  underwriting = { display_name = "Underwriting", tokens_per_minute = 500, monthly_quota = 100000 }
}
