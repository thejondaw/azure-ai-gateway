# 0002. Region & models: East US 2 + West US 3, gpt-4.1-mini Global

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

New Pay-As-You-Go subscription, US. Previous project lost a day to quota 0 & `SkuNotAvailable` - region is chosen by data. Portfolio reconstruction, no real customer data - cost beats data residency. Model must live longer than the project.

Checked 2026-12-08 with `az cognitiveservices model list`, `az cognitiveservices usage list`, `az cognitiveservices account list-skus`, `az provider show`, APIM `skus` REST API.

**Default quota, thousands TPM** (Reg = Regional Standard, DZ = Data Zone Standard, Gl = Global Standard):

| Region | gpt-5.4-mini DZ | gpt-5.4-mini Gl | gpt-4.1-mini Reg | text-embedding-3-small Reg / DZ |
| --- | --- | --- | --- | --- |
| eastus | 200 | 0 | 200 | 350 / 1000 |
| **eastus2** | 200 | 0 | 200 | 350 / 1000 |
| westus | 200 | 0 | 200 | 350 / 1000 |
| **westus3** | 200 | 0 | 200 | - / 1000 |
| northcentralus | 200 | 0 | 200 | - / 1000 |
| southcentralus | 200 | 0 | 200 | - / 1000 |
| centralus | 200 | 0 | - | - / 1000 |
| swedencentral | 200 | 0 | 200 | - / 1000 |

gpt-4.1-mini Global: 200 in ALL 8 regions. gpt-5-mini / gpt-5-nano / gpt-5.4-nano: quota 0 in ALL regions (Global & DZ). gpt-4.1-mini is `Legacy`, inference retires 2027-04-14. gpt-5.4-mini GA, retires 2027-09-21.

**Services:** Content Safety F0 + S0, AI Search, Container Apps - available in all 8. APIM Consumption - all except swedencentral; Basic v2 / Standard v2 / Premium v2 - all 8.

**Price, USD per 1M tokens** (Retail Prices API, eastus2):

| Model | Input | Cached input | Output |
| --- | --- | --- | --- |
| gpt-5.4-mini Global | 0.75 | 0.075 | 4.50 |
| gpt-5.4-mini Data Zone | 0.825 | 0.0825 | 4.95 |
| gpt-4.1-mini Global | 0.40 | 0.10 | 1.60 |
| gpt-4.1-mini Regional / DZ | 0.44 | 0.11 | 1.76 |
| text-embedding-3-small DZ | 0.022 | - | - |

## Decision

| What | Choice | Why |
| --- | --- | --- |
| Primary region | `eastus2` | All services & APIM tiers, regional embedding quota, widest capacity |
| Failover region | `westus3` | Same model & quota, different US geography |
| Chat model | `gpt-4.1-mini` 2025-04-14, Global Standard | Cheapest model with quota: 3x cheaper output than gpt-5.4-mini. gpt-5.4-mini Global quota = 0 |
| Embeddings | `text-embedding-3-small`, Global Standard | RAG demo |
| Capacity | 50K TPM per deployment | Enough for demo, leaves quota for second deployment & failover |

- Azure Policy allows ONLY these models & SKUs (`Microsoft.CognitiveServices/accounts/deployments`) and ONLY these 2 regions
- Model & region are variables - a quota change is a one-line PR

## Consequences

- Demo traffic ~2M tokens for the whole project = ~$1-2
- gpt-4.1-mini is `Legacy`, retires 2027-04-14 - after the project. Upgrade path: gpt-5.4-mini (DZ quota 200K) = change of one variable
- Global = request may be processed in any Azure region. Real insurer would pick Data Zone US (+10%)
- Policy demo: expensive models (gpt-5.4, gpt-4o) are "forbidden"
- Quota is per subscription per region: 2 regions = 2x headroom, real failover
