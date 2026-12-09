# 0004. Network modes: `lite` & `enterprise` behind one variable

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

Security requirement: data doesn't leave Azure, no keys, no public access to AI services. Full network isolation (private endpoints, VNet-integrated gateway, paid search tier) costs ~1.1 USD/hour - too much for daily development of a 5-20 USD project. A real platform team faces the same trade-off between dev and prod environments.

## Decision

One Terraform code base, `network_mode = "lite" | "enterprise"`:

| | `lite` (default) | `enterprise` |
| --- | --- | --- |
| When | All development | One demo session, then destroy |
| APIM | Basic v2, public | Standard v2, outbound VNet integration |
| Azure OpenAI x2 | Public endpoint, Entra ID ONLY (`disableLocalAuth`) | Private endpoint, public access disabled |
| AI Search | Free (shared, persistent layer) | Basic + private endpoint |
| Content Safety | F0 (shared, persistent layer) | S0 + private endpoint |
| Container Apps | Consumption env, public ingress | Workload profiles env (Consumption) in VNet, public ingress |
| RAG indexer | Container Apps Job | Same job - INSIDE VNet, runner can't reach private Search |
| Azure Policy | Audit public network access | **Deny** public network access |
| USD/hour | ~0.21 | ~1.13 |

- Identity is the same in both modes: no keys anywhere, managed identity + RBAC. Network is an EXTRA layer, not the only one
- Flag switches: resource SKUs, `public_network_access_enabled`, VNet + private endpoints + private DNS zones (`count`), Policy effect `Audit` -> `Deny`
- Free tiers (Search Free, Content Safety F0) live in the persistent layer: one per subscription & slow to release after delete - recreating them daily breaks apply

### Enterprise USD/hour (Retail Prices API, eastus2, 2026-12)

| Component | USD/hour |
| --- | --- |
| APIM Standard v2, 1 unit | 0.959 |
| AI Search Basic | 0.101 |
| 4 private endpoints (OpenAI x2, Search, Content Safety) | 0.040 |
| Container Apps VNet: load balancer + static IP | ~0.030 |
| 3 private DNS zones (0.50/month each) | 0.002 |
| Content Safety S0, tokens | per use, cents |
| **Total** | **~1.13** |

**Network:** VNet /24 - 3 subnets /27, NSG on each: `snet-apim` (delegated `Microsoft.Web/serverFarms`, APIM v2 requirement), `snet-app` (`Microsoft.App/environments`), `snet-pe`. Private DNS zones `privatelink.openai.azure.com`, `privatelink.cognitiveservices.azure.com`, `privatelink.search.windows.net`. Inbound stays public on purpose: gateway = front door with team key, app = demo UI

**Verification** `make verify-enterprise` (CI after enterprise apply): public access Disabled on every AI resource, model endpoint from internet = 403 even with Entra ID token, same call through gateway = 200, Policy denies creating public AI account

## Consequences

- Blob Storage dropped: documents in Git, baked into indexer image
- Interview story: "expensive isolation is a flag" - same code, same tests, different variable
- `enterprise` is tested rarely - `terraform test` with mocked provider covers both modes on every PR
- Switching mode on a live environment = destroy & apply (tier change APIM Basic v2 -> Standard v2 is possible, but private endpoints & DNS make in-place migration fragile)
