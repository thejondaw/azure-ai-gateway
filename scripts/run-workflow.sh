#!/usr/bin/env bash
# Dispatch Infrastructure workflow & follow THIS run - not the previous one: run-workflow.sh -f action=apply ...
set -euo pipefail

latest() { gh run list --workflow infrastructure.yaml --event workflow_dispatch --limit 1 --json databaseId --jq '.[0].databaseId // 0'; }

before=$(latest)
gh workflow run infrastructure.yaml --ref main "$@"

# New run appears in list after a few seconds
for _ in $(seq 30); do
  id=$(latest)
  if [ "$id" != "$before" ]; then
    gh run watch --exit-status "$id"
    exit
  fi
  sleep 2
done
echo "No new run after 60 s - check Actions tab" >&2
exit 1
