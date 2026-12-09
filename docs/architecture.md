# Architecture

## Lite (development, ~0.21 USD/hour)

```mermaid
flowchart LR
  subgraph teams[Teams]
    claims[claims apps]
    uw[underwriting apps]
  end
  user((Staff)) --> app

  subgraph prod[rg-aigw-prod - ephemeral, nightly destroy]
    app[AI assistant<br/>Entra sign-in, scale to zero]
    job[Indexer job]
    apim[API Management Basic v2<br/>token limits, Content Safety, metrics]
    oai1[Azure OpenAI eastus2<br/>priority 1]
    oai2[Azure OpenAI westus3<br/>priority 2]
  end

  subgraph global[rg-aigw-global - persistent, ~0 USD]
    search[AI Search Free]
    cs[Content Safety F0]
    appi[App Insights + Log Analytics]
    wb[FinOps workbook, burn alert, budget]
    policy[Azure Policy]
  end

  claims & uw -- team key --> apim
  app -- assistant & claims keys --> apim
  job -- claims key --> apim
  app -- managed identity, read --> search
  job -- managed identity, write --> search
  apim -- managed identity --> cs
  apim -- managed identity, failover pool --> oai1 & oai2
  apim -- token metrics: Team, Deployment --> appi --> wb
```

## Enterprise (one demo session, ~1.13 USD/hour)

Same code, `network_mode = "enterprise"` ([ADR-0004](adr/0004-network-modes.md)).

```mermaid
flowchart LR
  internet((Internet)) -- team key --> apim
  internet -- UI --> app
  internet -. 403 public access disabled .-x oai1

  subgraph vnet[VNet 10.20.0.0/24]
    subgraph snetapim[snet-apim /27]
      apim[APIM Standard v2<br/>outbound VNet integration]
    end
    subgraph snetapp[snet-app /27]
      app[RAG app]
      job[Indexer job]
    end
    subgraph snetpe[snet-pe /27 - private endpoints]
      pe1[PE OpenAI eastus2]
      pe2[PE OpenAI westus3]
      pe3[PE AI Search Basic]
      pe4[PE Content Safety S0]
    end
    dns[(Private DNS<br/>privatelink.*)]
  end

  apim --> pe1 --> oai1[Azure OpenAI eastus2]
  apim --> pe2 --> oai2[Azure OpenAI westus3]
  apim --> pe4 --> cs[Content Safety S0]
  app & job -- gateway --> apim
  app & job --> pe3 --> search[AI Search Basic]
  policy[Azure Policy: DENY public access<br/>tag network-mode=enterprise] -.-> oai1 & search & cs
```

## One chat request

```mermaid
sequenceDiagram
  autonumber
  participant A as Team app
  participant G as API Management
  participant S as Content Safety
  participant M as Azure OpenAI (pool)
  participant L as App Insights
  A->>G: POST /openai/deployments/gpt-4.1-mini/chat/completions<br/>api-key = team subscription key
  G->>G: Key -> team (product). No key = 401
  G->>G: llm-token-limit: team TPM & monthly quota. Over = 429 + Retry-After
  G->>S: Prompt Shields + harm categories (managed identity)
  S-->>G: Attack / harmful = 403 to app, model NOT called
  G->>M: Managed identity token. Priority 1, circuit breaker -> priority 2 on 429/5xx
  M-->>G: Answer + usage
  G->>L: llm-emit-token-metric: Team, Deployment, prompt & completion tokens
  G-->>A: Answer + x-ratelimit-remaining-tokens
```

## Platform features

| Feature | How | Where |
| --- | --- | --- |
| One entry point | APIM, Azure OpenAI-compatible API - any SDK, change base URL & key | `terraform/modules/gateway` |
| No keys | Entra ID everywhere, `local_auth` off, Policy denies keys; GitHub OIDC; team key = revocable APIM subscription, not Azure credential | [ADR-0006](adr/0006-identity-no-keys.md) |
| Team limits | `llm-token-limit` per team: tokens/minute + monthly quota | `config/teams.yaml` |
| Failover | Backend pool: eastus2 -> westus3, circuit breaker on 429/5xx | gateway module |
| Chargeback | Token metrics per team & model x list price -> workbook, burn rate alert, Entra groups read-only | `terraform/modules/finops` |
| Safety | Content Safety for ALL teams in gateway: jailbreak, injection, harm | [ADR-0012](adr/0012-safety-and-evals.md) |
| Quality | promptfoo evals after every deploy | `evals/` |
| Company assistant | Chat for any question + policy RAG, Entra ID sign-in, no secret | `app/`, [ADR-0013](adr/0013-assistant-and-sign-in.md) |
| Privacy | Logs without prompts (no `GatewayLlmLogs`), no client IP | gateway module |
| Governance | Policy initiative: regions, models, SKUs, no keys, private in enterprise | `terraform/modules/governance` |
| Cost guard | Ephemeral prod, nightly destroy, budget 20 USD, free tiers persistent | [ADR-0005](adr/0005-cost.md) |

## Teams

| Team | Tokens/min | Tokens/month |
| --- | --- | --- |
| `claims` | 20 000 | 2 000 000 |
| `underwriting` | 500 - hits 429 in demo | 100 000 |
| `assistant` | 30 000 - company chat | 1 000 000 |

New team = 1 block in `config/teams.yaml` -> gateway product & limits, Entra group, dashboard row, burn alert.

## FinOps workbook

**AI platform - cost by team** - Azure portal > Monitor > Workbooks, `rg-aigw-global`.

| Section | Shows |
| --- | --- |
| Cost per team | USD = tokens x list price (`token_prices` in global tfvars) |
| Tokens & cost by team and model | Prompt, cached, completion tokens, share of total |
| Cost over time | Per team |
| Monthly quota used | % of quota - gateway returns 429 at 100% |
| Requests rejected (429) | Token limit hits per team |
