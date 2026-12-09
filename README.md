# azure-ai-gateway

[![CI](https://github.com/thejondaw/azure-ai-gateway/actions/workflows/ci.yaml/badge.svg?branch=main)](https://github.com/thejondaw/azure-ai-gateway/actions/workflows/ci.yaml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/thejondaw/azure-ai-gateway/badge)](https://scorecard.dev/viewer/?uri=github.com/thejondaw/azure-ai-gateway)

Company-wide AI on **Azure**, safe & under budget: every employee and app reaches GPT through ONE gateway - with limits, attack protection and cost per team. Case study: insurance company (regulated).

```
Employees: chat in browser, coding agent ─┐
Team apps (any OpenAI SDK) ───────────────┼─> AI gateway (API Management) ─> GPT-4.1-mini, 2 regions
                                          │     ├ token limits per team -> 429
                                          │     ├ prompt attacks blocked -> 403
                                          │     └ token metrics -> cost per team
                                          └─ NO model keys anywhere: Entra ID & managed identities
```

| Problem | Answer | Proven live |
| --- | --- | --- |
| Staff paste work data into personal ChatGPT | Internal assistant with company sign-in, data stays in Azure | Chat & coding agent through gateway |
| AI keys copied into code | No keys at all, key access blocked by Azure Policy | Turning keys on -> denied by Policy |
| Nobody knows who spends what | Dashboard: cost per team, quota, burn-rate alert | Alert fired for over-spending team |
| One team eats everyone's capacity | Token limit per team | Team gets 429, others unaffected |
| Jailbreaks, harmful content | Content Safety in gateway + model filter | 15 automated evals after every deploy |
| Security wants a private network | `enterprise` mode: VNet, private endpoints only | Model unreachable from internet, works via gateway |

**See also:** [architecture](docs/architecture.md) · [5-minute demo](docs/demo.md) · [using it: chat, coding agent, privacy](docs/usage.md) · [decisions (ADRs)](docs/adr/)

| Mode | USD/hour |
| --- | --- |
| `lite` (default) - public endpoints, Entra ID only | ~0.21 + tokens |
| `enterprise` - private network | ~1.13 + tokens |
| destroyed (logs, dashboard, Policy stay) | ~0 |

Environment lives only while needed, destroyed nightly. Whole project ~14 USD ([cost](docs/adr/0005-cost.md)).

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
make bootstrap-check                          # Dry run
make bootstrap ALERT_EMAIL=you@example.com   # CI identities, Policy, budget, Entra app, repo variables
make apply                                   # Environment via CI (lite)
make destroy                                 # Or nightly at 08:00 UTC
```

## Commands

| Command | What |
| --- | --- |
| `make apply` / `make destroy` | Run Infrastructure workflow & follow it |
| `make apply MODE=enterprise CONFIRM=enterprise` | Private network mode |
| `make demo` | Teams, token limit 429, attack 403, no key 401 |
| `make evals` | 15 evals against live app (promptfoo) |
| `make verify-enterprise` | Private only, gateway works, Policy denies public |
| `make plan [MODE=enterprise]` | Plan with your `az login` |
| `make help` | All targets |

## URLs

| What | Where |
| --- | --- |
| AI assistant, gateway, evals result | Infrastructure workflow run summary after `apply` |
| Cost dashboard | Azure portal > Monitor > Workbooks > "AI platform - cost by team" |
| Metrics & logs | Log Analytics `log-aigw` |

## Map

```
terraform/live/global/      Permanent: CI identities, Policy, logs, dashboard
terraform/live/prod/        Ephemeral environment, applied by CI
terraform/modules/          Tested modules (mocked Azure)
config/teams.yaml           Teams & token limits - one source
app/                        AI assistant: chat + document search
data/docs/                  Insurance documents (fictional)
evals/                      promptfoo: quality & attacks
ansible/                    Bootstrap, index, demo, enterprise checks
.github/workflows/          CI, Infrastructure, Security
docs/                       Architecture, demo, usage, ADRs
```

## Tools

| Tool | Role | Driven by |
| --- | --- | --- |
| Terraform | All Azure resources, `terraform test` | `terraform/` |
| Azure API Management | AI gateway: limits, safety, metrics | `terraform/modules/gateway` |
| Azure Policy | Guardrails: regions, models, no keys, private | `terraform/modules/governance` |
| GitHub OIDC | CI -> Azure without secrets | `terraform/live/global` |
| Ansible | Bootstrap & live checks with assertions | `ansible/` |
| promptfoo | AI quality & attack evals | `evals/` |
| TFLint, Checkov, Trivy, gitleaks, zizmor | Lint & security scans | `make check` |
| mise, Renovate | Pinned tools, automated updates | `mise.toml`, `.github/renovate.json` |

## Workflow

| Workflow | Trigger | What |
| --- | --- | --- |
| CI | PR, push to `main` | All checks + plan -> ONE required check **CI OK** (~2-3 min) |
| Infrastructure | Manual, nightly | `apply` -> index docs -> (enterprise checks) -> evals; `destroy` |
| App | `app/` changes | Image -> GHCR |
| Security, Scorecard | `main`, weekly | Full scan, CodeQL, supply chain |

Trunk-based, squash, auto-merge: [CONTRIBUTING](CONTRIBUTING.md) · [Security](SECURITY.md)
