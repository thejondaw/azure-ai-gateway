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

**Company AI assistant** (demo app on the platform): Entra ID sign-in, two modes - **Assistant** (any question: code, tech, writing) and **Policies** (answers from insurance documents with citations). URL in Infrastructure workflow summary.

**Architecture:** [diagrams & features](docs/architecture.md) · **Demo:** [5-minute script](docs/demo.md) · **Decisions:** [ADRs](docs/adr/)

| Mode | What | USD/hour |
| --- | --- | --- |
| `lite` (default) | APIM Basic v2, free tiers, public endpoints with Entra ID ONLY | ~0.21 + tokens |
| `enterprise` | APIM Standard v2 in VNet, private endpoints, Policy DENY public | ~1.13 + tokens |
| destroyed | Global layer: logs, FinOps, Policy, free Search & Content Safety | ~0 |

Ephemeral environment, nightly destroy, budget 20 USD/month. Whole project ~14 USD ([ADR-0005](docs/adr/0005-cost.md)).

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
| `make app-auth` | Assistant sign-in: Entra redirect URI = current app URL |
| `make evals` | Evals against live app (promptfoo): assistant, policies, attacks |
| `make demo` | Teams through gateway, token limit 429, no key = no access |
| `make apply MODE=enterprise CONFIRM=enterprise` | Private network mode, ~1.13 USD/hour |
| `make bootstrap-check` / `make bootstrap ALERT_EMAIL=` | One-time Azure & GitHub setup (Ansible), dry run first |
| `make help` | All targets |

## URLs

| What | Where |
| --- | --- |
| Gateway, AI assistant | Infrastructure workflow run summary after `apply` |
| FinOps workbook | Azure portal > Monitor > Workbooks > "AI platform - cost by team" (`rg-aigw-global`) |
| Token metrics & logs | Log Analytics `log-aigw`: `AppMetrics`, `ApiManagementGatewayLogs`, `ContainerAppConsoleLogs` |
| Evals result | Infrastructure workflow run summary |

## Map

```
terraform/live/global/      Bootstrap layer: CI identities, RBAC, logs, budget, Policy - permanent
terraform/live/prod/        Ephemeral environment - applied by CI
terraform/modules/          Tested modules (terraform test, mocked Azure)
config/teams.yaml           Teams & token limits - ONE source for gateway, FinOps, demo
app/                        AI assistant: chat + policies RAG (FastAPI) - GHCR
data/docs/                  RAG documents (fictional)
evals/                      promptfoo evals: quality & attacks
ansible/                    Bootstrap, RAG index, demo, enterprise checks
scripts/                    infrastructure.sh (plan, apply, destroy + purge)
.github/workflows/          CI, PR hygiene, Infrastructure, Security, Scorecard
.githooks/                  pre-commit (fmt, secrets), pre-push (make check)
docs/                       Architecture, demo script, ADRs
```

## Tools

| Tool | Role | Driven by |
| --- | --- | --- |
| Terraform (azurerm 5) | Azure resources, `terraform test` | `terraform/` |
| Ansible | Bootstrap, RAG index job, demo & enterprise checks with assertions | `ansible/` |
| Azure Policy | Guardrails: regions, models, tiers, no keys, private in enterprise | `terraform/modules/governance` |
| GitHub OIDC | CI -> Azure without secrets: plan (Reader) & deploy identities | `terraform/live/global` |
| mise | Same tool versions locally & in CI | `mise.toml` |
| TFLint | Terraform lint (azurerm ruleset) | `.tflint.hcl` |
| gitleaks, Trivy | Secrets (history & files), IaC | `.gitleaks.toml`, `.trivyignore.yaml`, `trivy.yaml` |
| Checkov | IaC & workflow security | `.checkov.yaml` |
| promptfoo | RAG evals after every deploy | `evals/promptfooconfig.yaml` |
| actionlint, zizmor, shellcheck | Workflows & scripts | - |
| CodeQL, OpenSSF Scorecard | Workflow SAST, repo posture - `main` & weekly | `.github/workflows/security.yaml` |
| Renovate | Actions, providers, tools updates | `.github/renovate.json` |

## Workflow

| Workflow | Trigger | What | Time |
| --- | --- | --- | --- |
| CI | PR, push to `main` | Path-filtered checks -> ONE required check **CI OK**. Plan lite & enterprise on PR | ~2-3 min |
| Pull Request | PR | Conventional Commits title, labels | seconds |
| Infrastructure | Manual (`main`), nightly | `apply` -> RAG index -> (enterprise checks) -> evals; `destroy` + purge | minutes |
| App | `app/`, `data/docs/` on PR & `main` | RAG image -> GHCR (PR: build only) | ~1 min |
| Security | Push to `main`, weekly | Full scan, CodeQL | - |
| Scorecard | Push to `main`, weekly | Supply chain posture | - |

Trunk-based, squash, auto-merge: [CONTRIBUTING](CONTRIBUTING.md) · Decisions: [ADRs](docs/adr/) · [Security](SECURITY.md)
