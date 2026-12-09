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

# Purge ONLY what this resource group soft-deleted. ASYNC: start & go - Azure purge can take 30+ min, nothing to wait for
# Soft-deleted = no cost, but blocks name & model quota (ADR-0008)
purge() {
  local sub name location
  sub=$(az account show --query id -o tsv)
  while IFS=$'\t' read -r name location; do
    [[ -n "$name" ]] || continue
    echo "Purge API Management $name"
    az rest --method delete -o none --url "https://management.azure.com/subscriptions/$sub/providers/Microsoft.ApiManagement/locations/$location/deletedservices/$name?api-version=2024-05-01" || true
  done < <(az apim deletedservice list --query "[?contains(serviceId || properties.serviceId || '', '/resourceGroups/$resource_group/')].[name, location]" -o tsv)

  while IFS=$'\t' read -r name location; do
    [[ -n "$name" ]] || continue
    echo "Purge Cognitive Services $name"
    az rest --method delete -o none --url "https://management.azure.com/subscriptions/$sub/providers/Microsoft.CognitiveServices/locations/$location/resourceGroups/$resource_group/deletedAccounts/$name?api-version=2024-10-01" || true
  done < <(az cognitiveservices account list-deleted --query "[?contains(id, '/resourceGroups/$resource_group/')].[name, location]" -o tsv)
}

# App image by DIGEST: tag :main moves, Terraform sees no change & never rolls new revision
app_image() {
  local repo="${GITHUB_REPOSITORY:-thejondaw/azure-ai-gateway}/rag-app" token digest
  token=$(curl -fsS "https://ghcr.io/token?scope=repository:$repo:pull" | jq -r .token)
  digest=$(curl -fsSI -H "Authorization: Bearer $token" -H "Accept: application/vnd.oci.image.index.v1+json" \
    "https://ghcr.io/v2/$repo/manifests/main" | tr -d '\r' | awk -F': ' 'tolower($1) == "docker-content-digest" {print $2}')
  [[ "$digest" == sha256:* ]] || { echo "No image ghcr.io/$repo:main - App workflow" >&2; exit 1; }
  echo "ghcr.io/$repo@$digest"
}

terraform -chdir="$dir" init -input=false -backend-config="storage_account_name=$TF_STATE_STORAGE_ACCOUNT"
case "$action" in
  plan)    terraform -chdir="$dir" plan -lock=false -var "network_mode=$mode" -var "app_image=$(app_image)" ;;
  apply)
    terraform -chdir="$dir" apply -auto-approve -var "network_mode=$mode" -var "app_image=$(app_image)"
    {
      echo "**Gateway:** $(terraform -chdir="$dir" output -raw gateway_url)/openai"
      echo "**RAG app:** $(terraform -chdir="$dir" output -raw app_url) - index & evals: next steps"
      echo "**Demo:** \`make demo\` - teams, token limit, no key = no access"
    } | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" ;;
  destroy)
    rc=0
    terraform -chdir="$dir" destroy -auto-approve -var "network_mode=$mode" || rc=$?
    purge # Even after failed destroy - whatever got deleted is freed
    exit "$rc" ;;
esac
