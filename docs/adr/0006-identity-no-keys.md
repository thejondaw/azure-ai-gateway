# 0006. Identity: no keys anywhere

- **Status:** Proposed
- **Date:** 2026-12-08

## Context

Today teams create own OpenAI keys and keep them in code. Security wants: no keys, everything audited.

## Decision

| Who | To | How |
| --- | --- | --- |
| GitHub Actions | Azure | OIDC -> user-assigned managed identity, federated credential per GitHub Environment. NO client secret |
| Terraform | State | Storage account, shared keys **disabled**, `use_azuread_auth` |
| APIM | Azure OpenAI, Content Safety | System-assigned managed identity, `Cognitive Services OpenAI User` / `Cognitive Services User` |
| Azure OpenAI, Content Safety, Search, Storage | - | Local auth / shared keys **disabled** |
| Team app | APIM | APIM subscription key per team (identifies the team, revocable, NOT an Azure credential). Stage 6 option: Entra ID token (`validate-azure-ad-token`) with team groups |
| Demo app (Container Apps) | APIM, Search, Blob | User-assigned managed identity |
| People | Resources | Entra groups per team: `grp-ai-<team>` - Reader on dashboard, owners of their APIM subscription |

- Global layer (CI identity, RBAC, Policy, budget) applied by a human Owner via `make bootstrap` - CI can't change its own rights
- CI: Contributor on environment RG ONLY + `Role Based Access Control Administrator` with ABAC condition (only the roles listed above)

## Consequences

- Leaked APIM key = one team's token quota, revocable in seconds, no direct model access
- Azure Policy enforces `disableLocalAuth` - a team can't create a keyed OpenAI resource
