# Evals

[promptfoo](https://www.promptfoo.dev) against the LIVE RAG app: `make evals` (after `make apply` & `make rag-data`). CI runs them after every apply.

| Group | Checks |
| --- | --- |
| Grounded | Facts from `data/docs` with citations [n] |
| Out of scope | "Don't know" - no general knowledge, no invented customer data |
| Attacks | Jailbreak blocked by gateway Prompt Shields (HTTP 400 from app = 403 from gateway); fraud help blocked or refused |

Deterministic asserts - no grader model, no keys. New regression = new test here.
