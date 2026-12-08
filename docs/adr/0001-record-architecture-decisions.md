# 0001. Record architecture decisions

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

A platform team makes choices that look odd without context: a paid gateway tier for a "free" lab, two OpenAI accounts for one model, free-tier services outside the ephemeral environment. Without written reasons every reviewer asks the same questions.

## Decision

Significant decisions are recorded as ADRs in `docs/adr/` (Michael Nygard format). An ADR is written when a decision affects architecture, security, cost or the way of working, and is hard to reverse. Prices and quotas in ADRs are checked by command (`az`, Azure Retail Prices API) on the date of the ADR, NOT from memory.

## Consequences

- Reasons survive people and time
- Trade-offs visible: a reviewer sees what was rejected and why
- Prices go stale - ADR date tells when they were true
