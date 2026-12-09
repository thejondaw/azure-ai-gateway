# 0011. Ansible for configuration & data plane, Terraform for resources

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

No VMs - Ansible's classic job (server configuration) doesn't exist here. But some steps fit Terraform badly:

- **Bootstrap** - runs BEFORE Terraform state exists (chicken & egg), plus GitHub settings. A 100-line bash script: not idempotent by design, no dry run
- **Data plane** - AI Search index, data source & indexer, demo documents in Blob. Terraform azurerm has no search index resource; REST calls from bash are fragile
- **Demo & verification** - two teams calling the gateway, enterprise-mode checks "public access denied". Steps with assertions, not resources

## Decision

| Tool | Owns | Examples |
| --- | --- | --- |
| Terraform | Azure resources & their RBAC, Policy | APIM, OpenAI, Search service, Container Apps, VNet |
| Ansible | One-time setup, configuration INSIDE resources, scenarios with assertions | Bootstrap, search index & documents, demo traffic, enterprise smoke tests |

| Stage | Playbook | What |
| --- | --- | --- |
| 2 | `bootstrap.yml` | Providers, state storage, global layer (`community.general.terraform`), GitHub environment, variables, ruleset |
| 3 | `demo.yml` | Two teams through the gateway, one hits token limit (429) |
| 5 | `rag-data.yml` | Search index, chunks of `data/docs`, embeddings through gateway, upload (Entra ID, NO admin keys). Documents in Git, NOT Blob: Search Free has no managed identity for indexers. CI runs it after apply |
| 7 | `verify-enterprise.yml` | Public endpoints refuse, Policy denies public access |

- `azure.azcollection` & `community.general` pinned in `ansible/requirements.yml`, Python deps in `.venv` (`make setup`)
- Auth: your `az login` (`ANSIBLE_AZURE_AUTH_SOURCE=cli`) locally, OIDC login in CI - NO service principal secrets
- `make bootstrap-check` = `--check --diff`: what changes in Azure & GitHub + Terraform plan of global layer
- ansible-lint (production profile) in `make check` & CI

## Consequences

- One rule: resource = Terraform, configuration inside it = Ansible - no overlap, no drift fights
- `.venv` with Azure SDK (~80 packages, ~20 s with uv) - local & CI only when `ansible/` changes
- NOT used for: anything Terraform manages, Container Apps deploy (CI + `az containerapp update`)
