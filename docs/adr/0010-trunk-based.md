# 0010. Branching: trunk-based

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

A platform repository: infrastructure, policies, gateway configuration. No versioned application artifacts to stabilize & promote. One engineer, many small changes, environment created from `main` (ADR-0007). Previous project used GitFlow-lite - back-merges & release branches were ceremony without benefit here.

## Decision

- `main` + short-lived branches (`feat/*`, `fix/*`, `docs/*`, `ci/*`), squash merge, Conventional Commits title
- `main` protected by ruleset (`make bootstrap`): PR ONLY, green **CI OK**, linear history, NO force-push, 0 approvals (solo)
- `gh pr merge --auto --squash` - merges itself when green
- Infrastructure applied ONLY from `main` (GitHub Environment `prod` allows protected branches only)

## Consequences

- No release branches, no back-merges
- `main` is always the deployed truth
- With more engineers: required approvals = 1, CODEOWNERS for `terraform/modules/governance/`
