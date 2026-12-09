# Demo script - 5 minutes

**Before** (10 min, not on camera): `make apply` (CI also fills RAG index & runs evals), then `make demo` once - FinOps workbook gets fresh data. Open tabs: workflow run summary, RAG app, Azure portal workbook, repo.

| Time | Show | Say |
| --- | --- | --- |
| 0:00 | README table "Problem / Platform answer" | Insurance company, regulated. Staff paste data into personal ChatGPT, teams keep OpenAI keys in code, nobody knows AI spend. One governed entry point fixes all three |
| 0:30 | [Architecture](architecture.md) - lite diagram | Every model call goes through API Management. Models have keys DISABLED - gateway reaches them with managed identity. Two regions, failover pool |
| 1:00 | Terminal: `make demo` | Two teams, own keys, own limits. Underwriting hits its 500 tokens/min - **429**, claims unaffected. Prompt attack - **403** from Content Safety before model. No key - **401**. Direct model call - refused |
| 2:00 | AI assistant: sign in with company account. **Assistant**: "Write a SQL query: claims per month". **Policies**: "Is water damage from a burst pipe covered?", then "What is the capital of France?" | Internal ChatGPT replacement: employees only (Entra ID), every call through gateway. Policies answers ONLY from documents with citations - "I don't know" otherwise. Chat & RAG charged to different teams |
| 2:45 | Portal: workbook "AI platform - cost by team" | Chargeback: tokens x price per team, quota used, 429s. Burn rate alert warns BEFORE a team hits its quota. Finance & teams see it via Entra groups, read-only |
| 3:30 | Workflow run summary: evals | Every deploy fills index & runs 15 evals: code help, facts with citations, refusals, jailbreaks blocked. Failed eval = red deploy |
| 4:00 | `terraform/live/prod/main.tf`, `network_mode` + [enterprise diagram](architecture.md#enterprise-one-demo-session-113-usdhour) | Private network is a flag: same code -> VNet, private endpoints, Policy DENY. ~1.13 USD/hour, so one session then destroy. `make verify-enterprise` proves: model from internet 403, through gateway 200, Policy blocks public account |
| 4:30 | [ADRs](adr/), CI checks, `make destroy` | Every decision with price in ADR. No secrets in CI - OIDC. Environment ephemeral: nightly destroy, budget 20 USD. Whole project ~14 USD |

## Questions to expect

| Question | Answer |
| --- | --- |
| Why APIM, not LiteLLM on AKS? | Managed, native token limits & metrics, Entra ID, no cluster to run. Task said NO Kubernetes. [ADR-0003](adr/0003-ai-gateway-apim-v2.md) |
| Why not Consumption tier? | No `llm-token-limit` - the core feature. Basic v2 is cheapest tier with it |
| Team key - isn't it a secret? | Identifies team, revocable in seconds, NOT an Azure credential. Production: app identity + `validate-azure-ad-token` |
| Tokens bucket vs counter? | v2 refills continuously - short bursts don't hit limit. Demo uses long answers |
| Why evals after merge, not on PR? | Evals need live models; PR has no environment (cost). Production: staging + evals on PR. [ADR-0012](adr/0012-safety-and-evals.md) |
| Cost real vs dashboard? | Dashboard = list price x tokens; Global deployment bills by token - difference only discounts |
