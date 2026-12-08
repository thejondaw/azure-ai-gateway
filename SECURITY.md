# Security Policy

## Reporting a vulnerability

**Do not open a public issue.** Report privately via [GitHub Security Advisories](../../security/advisories/new). Answer within 7 days.

## Design

| Concern | How | ADR |
| --- | --- | --- |
| Credentials | NO keys: OIDC for CI, managed identities, key access disabled & enforced by Policy | [0006](docs/adr/0006-identity-no-keys.md) |
| CI rights | Deploy identity: Contributor on prod RG ONLY, may grant ONLY listed roles (ABAC). Plan identity: Reader | [0006](docs/adr/0006-identity-no-keys.md) |
| Guardrails | Policy as code: regions, models, tiers, no keys, private in enterprise | [0009](docs/adr/0009-governance.md) |
| Network | `lite`: public endpoints, Entra ID ONLY. `enterprise`: private endpoints, public access denied | [0004](docs/adr/0004-network-modes.md) |
| Audit | Activity log & gateway logs -> Log Analytics, survive destroy. NO prompts or personal data in logs | [0005](docs/adr/0005-cost.md) |
| Supply chain | Actions pinned by SHA, tools pinned in `mise.toml`, Renovate, Scorecard | [0007](docs/adr/0007-fast-ci.md) |

## Known & accepted

`lite` mode exposes AI services on public endpoints (Entra ID ONLY) - cost trade-off, reported by Policy in audit mode ([ADR-0004](docs/adr/0004-network-modes.md)). Accepted scanner findings are listed with reasons in `.checkov.yaml` & `.trivyignore.yaml`.
