# Using the platform

How employees use the gateway & what happens with their data.

## Chat in browser

Company AI assistant - URL in Infrastructure workflow summary after `make apply`. Sign in with company (Entra ID) account.

| Tab | What | Team billed |
| --- | --- | --- |
| Assistant | Any question: code, tech, writing. History kept in browser tab only | `assistant` |
| Policies | Answers ONLY from insurance documents, with citations | `claims` |

## Coding agent (terminal)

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
| Limits | Team `assistant`: 30K tokens/min - big files hit 429. One key per team, not per user yet ([ADR-0013](adr/0013-assistant-and-sign-in.md)) |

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
