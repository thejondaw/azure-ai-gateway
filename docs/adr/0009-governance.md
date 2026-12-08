# 0009. Governance: Policy as code on platform resource groups

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

Security & finance want rules that hold even when someone bypasses Terraform: no keys, approved models only, no expensive tiers, data services private in enterprise mode, cost attributable to a team. Documentation alone doesn't stop a `az cognitiveservices account deployment create` from a laptop.

The subscription is a shared sandbox (other labs live there) - subscription-wide Deny would break them.

## Decision

One custom initiative **AI platform guardrails** (`terraform/modules/governance`, tested with `terraform test`), assigned to `rg-aigw-global` & `rg-aigw-prod` by the global layer.

| Rule | Source | Effect |
| --- | --- | --- |
| Regions: eastus2, westus3 ONLY | Built-in Allowed locations | Deny |
| Models: `gpt-4.1-mini`, `text-embedding-3-small`; deployment type GlobalStandard ONLY | Custom | Deny |
| APIM tiers: Basic v2, Standard v2 ONLY - no 30-60 min classic tiers | Custom | Deny |
| AI Search tiers: free, basic ONLY | Custom | Deny |
| AI Services key access disabled | Built-in | Deny |
| AI Search local auth disabled | Built-in | Deny |
| Storage shared key disabled | Built-in | Deny |
| Tagged `network-mode=enterprise` -> public network access disabled (AI Services, Search, Storage) | Custom | Deny |
| AI Services restrict network access | Built-in | Audit - lite gap visible in compliance dashboard |
| Inherit `project` & `cost-center` from resource group | Built-in | Modify |

- `network-mode` tag set by Terraform from `var.network_mode` - same flag drives resources AND the rule that checks them (ADR-0004)
- Real company: same initiative at management group scope, exemptions via PR
- Policy changes = global layer = Owner (`make bootstrap`). CI identity can't assign or exempt
- Entra groups per team - with teams in stage 3 (global layer, Owner)

## Consequences

- Demo: `az ... deployment create --model-name gpt-4o` -> `RequestDisallowedByPolicy` with readable message
- New model = PR to `allowed_models` + `make bootstrap`
- Policy assignment takes up to 30 min to start enforcing after first bootstrap
