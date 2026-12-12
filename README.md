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
make destroy                                 # Or nightly 02:00 Chicago, ONLY if up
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

## Coding agent

Any agent with Azure OpenAI support works through the gateway: tool calling & streaming verified. Example - [aider](https://aider.chat) in terminal (fish), key of team `assistant`:

```fish
set id (az apim list -g rg-aigw-prod --query "[0].id" -o tsv)
set -x AZURE_API_KEY (az rest --method post --url "https://management.azure.com$id/subscriptions/assistant/listSecrets?api-version=2024-05-01" --query primaryKey -o tsv)
set -x AZURE_API_BASE (az apim list -g rg-aigw-prod --query "[0].gatewayUrl" -o tsv)
set -x AZURE_API_VERSION 2024-10-21
uvx --python 3.12 --from aider-chat aider --model azure/gpt-4.1-mini --analytics-disable
```

| Note | Why |
| --- | --- |
| `--python 3.12` | Newest Python has no prebuilt wheels for aider deps |
| `--analytics-disable` | Aider usage analytics off - nothing leaves company except to gateway |
| Cline, Roo Code, Continue | Provider Azure OpenAI: same URL, key, deployment `gpt-4.1-mini`, API version `2024-10-21` |
| NOT Codex CLI | Needs Responses API - gateway exposes chat & embeddings only |
| Limits | Team `assistant`: 30K tokens/min - big files hit 429. One key per team, not per user yet ([ADR-0013](docs/adr/0013-assistant-and-sign-in.md)) |

## Data & privacy

| Question | Answer |
| --- | --- |
| Who runs the model? | **Microsoft** (Azure OpenAI), in our subscription. OpenAI the company gets NO prompts, NO outputs |
| Used for training? | No - [Azure OpenAI data terms](https://learn.microsoft.com/legal/cognitive-services/openai/data-privacy) |
| Who owns generated code? | Customer (company) - Microsoft Product Terms. Plus Microsoft Customer Copyright Commitment |
| Logged by us? | Token counts, team, status ONLY. NO prompt or answer bodies, NO client IP (`terraform/modules/gateway`). Chat history - browser tab only |
| Stored by Microsoft? | Abuse monitoring may keep prompts up to 30 days, reviewable by authorized Microsoft staff. Opt-out = "modified abuse monitoring" (approval required) |
| Where processed? | `GlobalStandard` deployments: inference in ANY Azure region. Data residency -> `DataZone` or regional `Standard` deployment |
| Network | Lite: public endpoints + Entra ID. Enterprise: private endpoints only, traffic stays in VNet |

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
| Infrastructure | Manual, nightly 02:00 Chicago | `apply` -> index docs -> (enterprise checks) -> evals; `destroy` |
| App | `app/` changes | Image -> GHCR |
| Security, Scorecard | `main`, weekly | Full scan, CodeQL, supply chain |

Trunk-based, squash, auto-merge: [CONTRIBUTING](CONTRIBUTING.md) · [Security](SECURITY.md)
