# Repo style: human-readable, no AI slop

Reorganize this repo so it looks written by a human: short, clear, nothing extra.
Don't change behavior or logic. Don't touch app code unless asked. Check everything (linters, tests) before finishing.

## Comments

- Few. Only WHY or non-obvious things. Never restate the code
- Telegraphic: no articles, no filler. "Registry FIRST - it blocks network deletion"
- Start with Capital letter. KEY words in CAPS: ONLY, NEVER, FIRST, NOT, ALL
- One line where possible. Header of a file = 1-2 lines: what it is
- No links to docs unless really needed. No history ("changed from X"), no "Note:", no essays
- Inline comment after value when short: `instances: 3 # Primary + 2 replicas`

## Scripts & output

- Messages short: "No cluster - mise run up", not full sentences
- Usage in header: `# Cluster: up | stop | down`
- Remove dead code, unused options, support for tools no longer used

## README

- Only what a person needs. Nobody reads walls of text
- Order: 1-2 lines what it is -> Start -> Commands -> URLs -> Map -> Tools -> Workflow
- Start = literal copy-paste commands from a ZERO system: install deps, permissions, shell setup, run. Per OS where it differs
- Map = directory tree with 3-6 word description per line
- Tools = table: Tool | Role | Driven by (config file/command)
- Tables over paragraphs. No marketing, no "This project aims to..."

## Structure

- Group related things; one concept = one place. Merge tiny scripts doing the same job
- Names = what it does (`urls`, not `grafana` if it prints all URLs)
- Repeated blocks (CI setup, etc.) -> one reusable piece

## Commits

- Conventional Commits, type lowercase, title Capitalized, short (<= 50 chars), no period:
  `feat: Add Telegram alerts`, `fix(api): Handle DB timeout`, `chore: Simplify repo`
- Body optional: short bullets, what changed, no fluff:
  ```
  chore: Simplify repo

  - Short comments & README
  - Docker only, Podman removed
  - Higher resource limits
  ```
- Shell is fish: NO heredoc. Commit via `printf '%s\n' 'title' '' '- bullet' | git commit -F -`
- No AI / Claude attribution in commits. Don't commit or push yourself - give me commands

## Talking to me

- Short answers. Facts, commands, results. No long walls of text
