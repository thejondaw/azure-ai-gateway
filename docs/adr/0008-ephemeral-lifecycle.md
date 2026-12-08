# 0008. Ephemeral lifecycle: soft-delete & Azure-created leftovers

- **Status:** Proposed
- **Date:** 2026-12-08

## Context

Environment is applied & destroyed daily. Previous project: destroy failed on resources Azure created outside Terraform; soft-deleted names blocked re-apply.

## Decision

| Problem | Resource | Fix |
| --- | --- | --- |
| Soft-delete blocks name (48 h) | API Management | Random suffix per apply; purge after destroy (`az apim deletedservice purge`) |
| Soft-delete blocks name & **quota** | Azure OpenAI, Content Safety (Cognitive Services) | Random suffix; purge after destroy (`az cognitiveservices account purge`) - soft-deleted account keeps model quota |
| Soft-delete | Key Vault | Not used - no secrets to store |
| Created by Azure | App Insights Smart Detection action group | App Insights in persistent layer; provider `prevent_deletion_if_contains_resources = false` |
| Created by Azure | Container Apps env infrastructure RG (VNet mode) | Deleted with env; destroy waits |
| Created by Azure | Private DNS zone links, NICs of private endpoints | Owned by Terraform resources, destroyed in dependency order |
| One per subscription | AI Search Free, Content Safety F0 | Persistent layer, NOT destroyed nightly (ADR-0004) |

- Destroy script: `terraform destroy` -> purge soft-deleted APIM & Cognitive Services from this environment -> delete leftover RG
- Purge rights: custom role at subscription scope with ONLY `deletedservices/delete` & `deletedAccounts/delete` for CI identity

## Consequences

- Each apply = new hostnames; demo app & evals read them from Terraform outputs
- Purge is irreversible - fine, environment holds no data that isn't in Git
