# Contributing

## Flow

Trunk-based ([ADR-0010](docs/adr/0010-trunk-based.md)): `main` + short-lived branches, squash merge.

```shell
git switch main && git pull
git switch -c feat/short-description
# ... change ...
git commit -m "feat: Add token limit per team"   # pre-commit: fmt & secrets
git push -u origin feat/short-description          # pre-push: make check (~1 min)
gh pr create --fill && gh pr merge --auto --squash # Merges itself when CI OK is green
```

`main`: PR ONLY, green **CI OK**, linear history, NO force-push.

## Commits

PR title becomes squash commit. `<type>(<optional scope>): <Capitalized subject>` - ≤50 chars, NO period. Breaking: `feat!: ...`

| Type | When | Label |
| --- | --- | --- |
| `feat` | New functionality | feature |
| `fix`, `perf` | Bug fix, performance | bug |
| `docs` | Docs ONLY | documentation |
| `refactor`, `test`, `build`, `ci`, `chore`, `revert` | Everything else | maintenance |

## Checks

| Where | When | What |
| --- | --- | --- |
| pre-commit hook | `git commit` | Terraform fmt, gitleaks on staged files |
| pre-push hook | `git push` | `make check` - same as CI. Skip once: `--no-verify` |
| CI | PR, `main` | Path-filtered: Terraform, IaC scanners, workflow linters, secrets ALWAYS |
| CI plan | PR changing `terraform/` | `plan` lite & enterprise with read-only identity - job summary |
| Security | `main`, weekly | Full scan, CodeQL |

ANY finding blocks. Fix it or accept with reason in `.checkov.yaml`, `.trivyignore.yaml`, `.tflint.hcl`.

## Terraform

| Layer | Applied by | Lifetime |
| --- | --- | --- |
| `terraform/live/global` | `make bootstrap` (Owner, Ansible runs Terraform) | Permanent: CI identities & rights, logs, budget, Policy |
| `terraform/live/prod` | Infrastructure workflow (CI) | Ephemeral: destroyed nightly |

- Module = `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`, `tests/*.tftest.hcl` (mocked provider)
- New resource: cost in USD/hour in PR description & [ADR-0005](docs/adr/0005-cost.md)
- Names get random suffix - soft-deleted APIM & Cognitive Services block names ([ADR-0008](docs/adr/0008-ephemeral-lifecycle.md))
- New role for platform identities: add to `grantable_roles` in global layer - CI can't grant anything else
- Azure resource = Terraform. Configuration INSIDE a resource (search index, documents) or one-time setup = Ansible ([ADR-0011](docs/adr/0011-ansible.md))
- New model or tier: `allowed_models` / governance variables, `make bootstrap` ([ADR-0009](docs/adr/0009-governance.md))
