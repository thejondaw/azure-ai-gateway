# azure-ai-gateway

[![CI](https://github.com/thejondaw/azure-ai-gateway/actions/workflows/ci.yaml/badge.svg?branch=main)](https://github.com/thejondaw/azure-ai-gateway/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/thejondaw/azure-ai-gateway/badge)](https://scorecard.dev/viewer/?uri=github.com/thejondaw/azure-ai-gateway)

Enterprise AI platform on **Microsoft Azure**: one governed entry point to LLMs for the whole company. Platform engineering case study - insurance company, regulated industry.

| Problem today | Platform answer |
| --- | --- |
| Employees paste work data into personal ChatGPT | One internal gateway, data stays in Azure |
| Teams keep own OpenAI keys in code | NO keys: Entra ID & managed identities, key access disabled by Policy |
| Nobody knows AI spend per team | Token metrics per team & model -> chargeback dashboard, budget alerts |
| Security wants audit & control | Every request through API Management, Policy as code, private network as a flag |

## Status

| Stage | What | State |
| --- | --- | --- |
| 1 | Research: tiers, prices, region, ADRs | ✅ |
| 2 | Repository, CI, bootstrap (Ansible): OIDC, state, Policy, budget | ✅ |
| 3 | Azure OpenAI + API Management: per-team token limits & metrics | ✅ |
| 4 | FinOps: cost per team dashboard, alerts | ✅ |
| 5 | Demo RAG app on Container Apps through the gateway | ✅ |
| 6 | Content Safety, prompt injection tests, evals in CI | ✅ |
| 7 | Enterprise mode: VNet, private endpoints, Policy deny | ✅ code, ⏳ live run |
| 8 | Diagrams, demo script | |

## Gateway

```
Team app --api-key (team subscription)--> API Management (Basic v2)
                                            | llm-token-limit per team (TPM + monthly quota)
                                            | llm-emit-token-metric: Team, Deployment -> App Insights
                                            | managed identity, NO model keys
                                            v
                                   Pool: Azure OpenAI eastus2 (priority 1)
                                         Azure OpenAI westus3 (priority 2, on 429/5xx - circuit breaker)
```

| Team | Tokens/min | Tokens/month |
| --- | --- | --- |
| `claims` | 20 000 | 2 000 000 |
| `underwriting` | 500 - hits 429 in demo | 100 000 |

Teams use any Azure OpenAI SDK: endpoint = gateway URL, `api_key` = team subscription key. New team = 1 block in `config/teams.yaml` - gateway limits, Entra group, dashboard & alert follow.

## FinOps

Workbook **AI platform - cost by team** (Azure portal > Monitor > Workbooks, rg-aigw-global):

| Section | Shows |
| --- | --- |
| Cost per team | USD = tokens x list price (`token_prices` in global tfvars) |
| Tokens & cost by team and model | Prompt, cached, completion tokens, share of total |
| Cost over time | Per team |
| Monthly quota used | % of team quota - gateway returns 429 at 100% |
| Requests rejected (429) | Token limit hits per team |

- **Burn rate alert:** team used >= 80% of its daily share (monthly quota / 30) in 24 h - warning BEFORE 429
- **Access:** Entra groups `grp-aigw-<team>` & `grp-aigw-finance` - read ONLY (dashboard + logs)
- **Persistent:** global layer - cost history survives nightly destroy

## RAG app

Insurance policy assistant - answers staff questions from policy documents, cites sources.

```
Browser -> Container App (scale to zero) --team key--> Gateway -> text-embedding-3-small, gpt-4.1-mini
                    | managed identity (Search Index Data Reader)
                    v
           AI Search Free: hybrid search (keywords + vectors) over data/docs
```

- **Documents:** `data/docs/` - FICTIONAL insurer, `## ` section = chunk. Baked into image; indexer job embeds through gateway & uploads (`make rag-data`)
- **Image:** GHCR, built by App workflow on main - free (ACR Basic ~5 USD/month)
- **Tokens** charged to team `claims` (`app_team`) - visible in FinOps workbook

## Safety & evals

- **Gateway Content Safety** (all teams): Prompt Shields + harm categories on every chat call. Blocked = 403 before model, 0 model tokens
- **Evals** ([evals/](evals/README.md)): 11 promptfoo checks - grounded facts, refusals, attacks blocked. Run after every apply, failed = red deploy (ADR-0012)

## Start

Tools: [mise](https://mise.jdx.dev) (versions in [mise.toml](mise.toml)), `az`, `gh`, `make`.

```shell
git clone https://github.com/thejondaw/azure-ai-gateway.git && cd azure-ai-gateway
make setup    # Tools, Ansible (.venv) & git hooks
make check    # ALL checks CI runs, no Azure needed
```

Azure, once per subscription (**Owner**):

```shell
az login
gh auth login
make bootstrap-check                          # Dry run: what changes + global layer plan
make bootstrap ALERT_EMAIL=you@example.com   # Providers, state, CI identities, Policy, budget, repo variables & rules
make apply                                   # Environment via CI (lite, ~0.21 USD/hour)
make destroy                                 # Or nightly at 08:00 UTC
```

## Commands

| Command | What |
| --- | --- |
| `make setup` | Install tools (mise) & git hooks |
| `make check` | fmt, TFLint, `terraform test`, ansible-lint, gitleaks, Checkov, Trivy, actionlint, zizmor, shellcheck |
| `make plan [MODE=enterprise]` | Plan prod with your `az login` |
| `make apply` / `make destroy` | Run Infrastructure workflow & follow it |
| `make rag-data` | RAG index: run indexer job inside environment |
| `make verify-enterprise` | Enterprise: private only, gateway path works, Policy denies public |
| `make evals` | RAG evals against live app (promptfoo) |
| `make demo` | Teams through gateway, token limit 429, no key = no access |
| `make apply MODE=enterprise CONFIRM=enterprise` | Private network mode, ~1.1 USD/hour |
| `make bootstrap-check` / `make bootstrap ALERT_EMAIL=` | One-time Azure & GitHub setup (Ansible), dry run first |
| `make help` | All targets |

## Cost

| Mode | When | USD/hour |
| --- | --- | --- |
| `lite` (default) | Development: APIM Basic v2, free tiers, public endpoints with Entra ID ONLY | ~0.21 + tokens |
| `enterprise` | One demo session: APIM Standard v2, VNet, private endpoints, Policy Deny | ~1.12 + tokens |
| destroyed | Global layer only | ~0 |

Whole project ~13-14 USD. Budget 20 USD/month with alerts. Details: [ADR-0005](docs/adr/0005-cost.md).

## Map

```
terraform/live/global/      Bootstrap layer: CI identities, RBAC, logs, budget, Policy - permanent
terraform/live/prod/        Ephemeral environment - applied by CI
app/                        RAG demo app (FastAPI) - image in GHCR
data/docs/                  RAG documents (fictional)
evals/                      promptfoo evals: quality & attacks
config/teams.yaml           Teams & token limits - ONE source for gateway, FinOps, demo
terraform/modules/          Tested modules (terraform test, mocked Azure)
ansible/                    Configuration & data plane: bootstrap, later search index & demo data
scripts/                    infrastructure.sh (plan, apply, destroy + purge)
.github/workflows/          CI, PR hygiene, Infrastructure, Security, Scorecard
.githooks/                  pre-commit (fmt, secrets), pre-push (make check)
docs/adr/                   Architecture decisions
```

## Tools

| Tool | Role | Driven by |
| --- | --- | --- |
| Terraform (azurerm 5) | Azure resources, `terraform test` | `terraform/` |
| Ansible (azure.azcollection) | Bootstrap, data plane: search index, documents, demo scenarios | `ansible/` |
| Azure Policy | Guardrails: regions, models, tiers, no keys, private in enterprise | `terraform/modules/governance` |
| GitHub OIDC | CI -> Azure without secrets: plan (Reader) & deploy identities | `terraform/live/global` |
| mise | Same tool versions locally & in CI | `mise.toml` |
| TFLint | Terraform lint (azurerm ruleset) | `.tflint.hcl` |
| gitleaks, Trivy | Secrets (history & files), IaC | `.gitleaks.toml`, `.trivyignore.yaml`, `trivy.yaml` |
| Checkov | IaC & workflow security | `.checkov.yaml` |
| actionlint, zizmor, shellcheck | Workflows & scripts | - |
| CodeQL, OpenSSF Scorecard | Workflow SAST, repo posture - `main` & weekly | `.github/workflows/security.yaml` |
| Renovate | Actions, providers, tools updates | `.github/renovate.json` |

## Workflow

| Workflow | Trigger | What | Time |
| --- | --- | --- | --- |
| CI | PR, push to `main` | Path-filtered checks -> ONE required check **CI OK**. Plan lite & enterprise on PR | ~2-3 min |
| Pull Request | PR | Conventional Commits title, labels | seconds |
| Infrastructure | Manual (`main`), nightly | `plan`, `apply`, `destroy` + purge soft-deleted | minutes |
| Security | Push to `main`, weekly | Full scan, CodeQL | - |
| Scorecard | Push to `main`, weekly | Supply chain posture | - |

Trunk-based, squash, auto-merge: [CONTRIBUTING](CONTRIBUTING.md) · Decisions: [ADRs](docs/adr/) · [Security](SECURITY.md)
