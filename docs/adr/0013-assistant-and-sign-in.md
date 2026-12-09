# 0013. Company assistant & Entra ID sign-in

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

- Platform goal #1: staff stop pasting work data into personal ChatGPT. Needs an internal chat for ANY question, not only policy search (RAG)
- Company tool = employees only. Open URL + team key limits cost, not access
- App URL changes every apply (ephemeral environment, ADR-0008) - Entra redirect URI must follow
- No secrets anywhere (ADR-0006)

## Decision

**One app, two modes:**

| Mode | What | Team (chargeback) |
| --- | --- | --- |
| Assistant | General chat with history: code, tech, writing. History in browser tab only, last 20 messages / 8K chars (Content Safety window) | `assistant` - own line in FinOps |
| Policies | RAG over insurance documents with citations | `claims` |

**Sign-in - Container Apps Easy Auth + Entra ID:**

- Single-tenant app registration (`AzureADMyOrg`) - tenant users ONLY; anonymous -> login page; `/healthz` open for probes
- **NO client secret:** browser gets ID token (implicit grant); app code never handles tokens or passwords
- Evals & scripts: bearer token from `az account get-access-token --resource <client id>`. Azure CLI pre-authorized on scope `user_impersonation`
- Redirect URI: `make app-auth` (CI after apply) patches it via Graph. CI identity has `Application.ReadWrite.OwnedBy` - edits ONLY apps it owns; Terraform ignores redirect URIs

## Consequences

- Same gateway controls for chat: token limits, Content Safety (2 layers), metrics per team
- `make evals` needs `az login` of a tenant user
- Not per-user limits yet: all employees share team `assistant` quota. Next step: user identity -> gateway (`validate-azure-ad-token`, limit by `oid`)
- Graph permission is the only directory write CI has - scoped to owned apps
