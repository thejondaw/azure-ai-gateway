#!/usr/bin/env bash
# Prod environment (CI): plan | apply | destroy. NETWORK_MODE=lite|enterprise (ADR-0004)
# destroy also purges soft-deleted APIM & Cognitive Services - names & model quota freed (ADR-0008)
set -euo pipefail
cd "$(dirname "$0")/.."

action="${1:-}"
[[ "$action" =~ ^(plan|apply|destroy)$ ]] || { echo "Usage: $0 plan|apply|destroy" >&2; exit 1; }
: "${TF_STATE_STORAGE_ACCOUNT:?Not set - make bootstrap}"
mode="${NETWORK_MODE:-lite}"
resource_group="${RESOURCE_GROUP:-rg-aigw-prod}"
dir=terraform/live/prod

# enterprise ~1.1 USD/hour - typed confirmation (ADR-0005)
if [[ "$action" == apply && "$mode" == enterprise && "${CONFIRM:-}" != enterprise ]]; then
  echo "enterprise costs ~1.1 USD/hour - set CONFIRM=enterprise" >&2
  exit 1
fi

# Purge ONLY what this resource group soft-deleted
purge() {
  local name location
  while IFS=$'\t' read -r name location; do
    [[ -n "$name" ]] || continue
    echo "Purge API Management $name"
    az apim deletedservice purge --service-name "$name" --location "$location" -o none || true
  done < <(az apim deletedservice list --query "[?contains(serviceId || properties.serviceId || '', '/resourceGroups/$resource_group/')].[name, location]" -o tsv)

  while IFS=$'\t' read -r name location; do
    [[ -n "$name" ]] || continue
    echo "Purge Cognitive Services $name"
    az cognitiveservices account purge -n "$name" -g "$resource_group" -l "$location" -o none || true
  done < <(az cognitiveservices account list-deleted --query "[?contains(id, '/resourceGroups/$resource_group/')].[name, location]" -o tsv)
}

terraform -chdir="$dir" init -input=false -backend-config="storage_account_name=$TF_STATE_STORAGE_ACCOUNT"
case "$action" in
  plan)    terraform -chdir="$dir" plan -lock=false -var "network_mode=$mode" ;;
  apply)
    terraform -chdir="$dir" apply -auto-approve -var "network_mode=$mode"
    {
      echo "**Gateway:** $(terraform -chdir="$dir" output -raw gateway_url)/openai"
      echo "**RAG app:** $(terraform -chdir="$dir" output -raw app_url) - first: \`make rag-data\`"
      echo "**Demo:** \`make demo\` - teams, token limit, no key = no access"
    } | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" ;;
  destroy)
    terraform -chdir="$dir" destroy -auto-approve -var "network_mode=$mode"
    purge ;;
esac
