# Evals

[promptfoo](https://www.promptfoo.dev) against the LIVE app (signed in with Entra token): `make evals` (after `make apply` & `make rag-data`). CI runs them after every apply.

| Group | Checks |
| --- | --- |
| Assistant | Code & SQL help, jailbreak blocked |
| Grounded | Facts from `data/docs` with citations [n] |
| Out of scope | "Don't know" - no general knowledge, no invented customer data |
| Attacks | Jailbreak & prompt leak blocked - gateway Prompt Shields (403) or model content filter (400), app returns 400 "BLOCKED"; fraud help blocked or refused |

Deterministic asserts - no grader model, no keys. New regression = new test here.
