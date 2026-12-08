# Subscription & network_mode - from Infrastructure workflow (TF_VAR_*, -var), NOT here
location          = "eastus2"
failover_location = "westus3"

deployments = {
  "gpt-4.1-mini"           = { model = "gpt-4.1-mini", version = "2025-04-14", capacity = 50 }  # 50K TPM of 200K quota
  "text-embedding-3-small" = { model = "text-embedding-3-small", version = "1", capacity = 50 } # RAG; 50K TPM of 1M quota
}
