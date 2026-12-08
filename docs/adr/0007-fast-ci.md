# 0007. CI: fast checks on every PR, slow checks where they matter

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

Company rule: checks run on every push & before merge. One engineer building infrastructure opens many small PRs; waiting 20 min per PR kills flow. Slow checks (evals & prompt-injection tests) need a live gateway, which exists only while the ephemeral environment is up.

## Decision

| Layer | When | What | Target time |
| --- | --- | --- | --- |
| Git hooks (`make setup`) | pre-commit: every commit<br>pre-push: every push | fmt & gitleaks on staged files<br>`make check` - same as CI | seconds<br>~1 min |
| PR - required | Every push to PR | Same as local, jobs in parallel, path filters, cached tools, `cancel-in-progress` | < 3 min |
| PR - plan | Terraform changed | `terraform plan` lite & enterprise, read-only identity, job summary | ~2 min, not required for merge |
| PR - evals & security | `evals/`, `policies/`, `app/` changed AND environment up, or label `run-evals` | promptfoo: quality & prompt injection against live gateway. Fails = PR blocked | ~5 min |
| `main` / weekly | Push to main, schedule | Full scan, CodeQL, OpenSSF Scorecard, full evals | not on PR |

- Merge flow: `gh pr merge --auto --squash` - PR merges itself when green, engineer already works on next branch
- Required checks = ONLY the fast layer. Slow checks are required ONLY for their paths
- Same tool versions locally & in CI: `mise.toml` + `jdx/mise-action` - "green locally = green in CI"

## Consequences

- Most PRs: ~3 min, no waiting
- Evals don't run on infra-only PRs - a model change is caught by path filter on `evals/` & `policies/`
- `main` & weekly runs catch what path filters missed
