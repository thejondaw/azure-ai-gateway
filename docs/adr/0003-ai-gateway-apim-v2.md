# 0003. AI gateway: API Management v2 tiers

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

One governed entry point to LLMs: token limits per team, token metrics per team & model, failover, content safety, audit. Environment is created & destroyed daily, so the gateway must provision in minutes - classic tiers (Developer, Basic, Standard, Premium) take 30-60 min and are excluded.

AI policies by tier (Microsoft Learn, "APPLIES TO" lines, read 2026-12-08):

| Capability | Policy / feature | Consumption | Basic v2 | Standard v2 | Premium v2 |
| --- | --- | --- | --- | --- | --- |
| Token limit per team (TPM + quota) | `llm-token-limit` | **NO** | yes | yes | yes |
| Token metrics per team & model | `llm-emit-token-metric` | yes | yes | yes | yes |
| Semantic cache | `llm-semantic-cache-lookup/store` + Azure Managed Redis (RediSearch) | yes | yes | yes | yes |
| Load-balanced backend pool | backends | yes | yes | yes | yes |
| Circuit breaker (failover on 429) | backends | **NO** | yes | yes | yes |
| Content Safety / Prompt Shields | `llm-content-safety` | **unclear** (docs conflict) | yes | yes | yes |
| Request rate limit by key | `rate-limit-by-key` | **NO** | yes | yes | yes |
| Managed identity to backend | `authentication-managed-identity` | yes | yes | yes | yes |
| Log Analytics request logs | diagnostic settings | **NO** (App Insights only) | yes | yes | yes |
| Outbound VNet integration | - | no | **no** | yes | yes |
| Inbound private endpoint | - | no | **no** | yes | yes |
| VNet injection | - | no | no | no | yes |
| Request timeout | - | 30 s | none | none | none |
| Price, USD/hour (eastus2) | - | 0 (1M calls/month free) | **0.205** | **0.959** | 3.836 |
| Included calls / month | - | 1M | 10M | 50M | unlimited |

Soft-delete: deleted instance is kept 48 h and blocks the name; purge needs subscription-scope rights.

New `AIGateway` SKU appears in the ARM SKU list, but pricing page says "coming soon", no docs, no azurerm support - not usable today.

## Decision

| Mode (ADR-0004) | Tier | USD/hour | Why |
| --- | --- | --- | --- |
| `lite` | **Basic v2** | 0.205 | Cheapest tier with `llm-token-limit` & circuit breaker - the core of the platform |
| `enterprise` | **Standard v2** | 0.959 | Cheapest tier with VNet integration & private endpoint |

- Each team = APIM **product** + **subscription**; product policy sets the team's token limit; `llm-emit-token-metric` dimensions: Team (product), Model, Deployment, Region
- Backend pool: 2 Azure OpenAI accounts (eastus2 priority 1, westus3 priority 2), circuit breaker on 429/5xx
- APIM -> Azure OpenAI with system-assigned managed identity. Teams NEVER see an OpenAI key; local auth disabled on OpenAI
- Semantic cache: NOT built. Documented option (Azure Managed Redis Balanced B0, 0.016 USD/hour + embeddings), off for cost & simplicity
- Random name suffix every apply + `az apim deletedservice purge` after destroy

**Rejected:**

| Option | Why not |
| --- | --- |
| Consumption in `lite` | No token limit, no circuit breaker - the demo shows nothing |
| LiteLLM on Container Apps | Needs PostgreSQL for budgets & keys (+cost), own keys = what security wants to remove, not "Azure-native" |
| Classic tiers | 30-60 min to create, can't be ephemeral |
| Premium v2 | 3.8 USD/hour; VNet injection not needed - Standard v2 integration + private endpoint covers "data stays private" |

## Consequences

- `lite` is NOT free: 0.205 USD/hour while the environment is up. 40 dev hours = ~8 USD. Nightly destroy is mandatory
- Partial hours may bill as full hours - don't apply/destroy many times an hour
- Provisioning time of v2 to be measured at first apply ("minutes" per docs)
- **Failover not verified live:** pool & circuit breaker trip on 429/5xx from a model. Global deployments don't enforce small capacity strictly (1K TPM, 20 parallel calls - all 200), so 429 can't be forced on demand. Covered by `terraform test` (pool priorities) & config; a real regional 429/5xx is the only live trigger
