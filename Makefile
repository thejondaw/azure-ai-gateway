# Same checks as CI, locally. Usage: make help
# Tools & versions: mise.toml (mise install)

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

MODULES := $(notdir $(wildcard terraform/modules/*))
LIVE    := $(notdir $(wildcard terraform/live/*))
MODE    ?= lite
VENV    := .venv/bin
ANSIBLE := ANSIBLE_CONFIG=ansible/ansible.cfg

.PHONY: help
help: ## Show this help
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "} {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

.PHONY: setup
setup: ## Install tools (mise, Ansible in .venv) & git hooks
	mise install
	uv venv --quiet --allow-existing --python 3.13 .venv
	uv pip install --quiet --python .venv -r ansible/requirements.txt
	cd ansible && ../$(VENV)/ansible-galaxy collection install -r requirements.yml > /dev/null
	uv pip install --quiet --python .venv -r ansible/collections/ansible_collections/azure/azcollection/requirements.txt
	git config core.hooksPath .githooks
	@echo "Hooks: pre-commit (fmt, secrets), pre-push (make check)"

.PHONY: check
check: tf-fmt-check tf-lint tf-test ansible-lint security ## Run ALL checks CI runs (~1 min)

# Terraform

.PHONY: tf-fmt
tf-fmt: ## Format Terraform code
	terraform fmt -recursive terraform

.PHONY: tf-fmt-check
tf-fmt-check: ## Check formatting
	terraform fmt -check -recursive -diff terraform

.PHONY: tf-lint
tf-lint: ## TFLint
	tflint --init --config $(CURDIR)/.tflint.hcl > /dev/null
	tflint --recursive --config $(CURDIR)/.tflint.hcl --chdir terraform

.PHONY: tf-test
tf-test: ## Validate live layers & test modules (mocked providers, NO Azure access)
	@for layer in $(LIVE); do \
		echo "== live/$$layer"; \
		terraform -chdir=terraform/live/$$layer init -backend=false -input=false -lockfile=readonly > /dev/null; \
		terraform -chdir=terraform/live/$$layer validate -no-color | sed -n 1p; \
	done
	@for module in $(MODULES); do \
		echo "== modules/$$module"; \
		terraform -chdir=terraform/modules/$$module init -backend=false -input=false > /dev/null; \
		terraform -chdir=terraform/modules/$$module validate -no-color | sed -n 1p; \
		terraform -chdir=terraform/modules/$$module test -no-color | tail -1; \
	done

# Ansible

.PHONY: ansible-lint
ansible-lint: ## ansible-lint (production profile)
	@# Builtin callbacks oneline/tree deprecated in core 2.22 - NOT ours
	cd ansible && PATH=$(CURDIR)/.venv/bin:$$PATH ANSIBLE_DEPRECATION_WARNINGS=false ansible-lint --nocolor

# Security

.PHONY: security
security: ## Blocking scans: secrets, IaC, workflows, scripts
	gitleaks git --redact --no-banner --exit-code 1 .
	checkov --config-file .checkov.yaml
	trivy config --quiet --severity CRITICAL,HIGH,MEDIUM --ignorefile .trivyignore.yaml --exit-code 1 .
	actionlint
	zizmor --quiet --min-severity medium .github/workflows
	shellcheck scripts/*.sh .githooks/*

# Azure

.PHONY: bootstrap-check
bootstrap-check: ## Dry run of bootstrap: what would change + global layer plan
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/bootstrap.yml --check --diff

.PHONY: bootstrap
bootstrap: ## One-time Azure & GitHub setup (Owner): make bootstrap ALERT_EMAIL=you@example.com
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/bootstrap.yml -e alert_email="$(ALERT_EMAIL)"

.PHONY: plan
plan: ## Plan prod locally (your az login): make plan [MODE=enterprise]
	@TF_STATE_STORAGE_ACCOUNT=$$(gh variable get TF_STATE_STORAGE_ACCOUNT) TF_VAR_subscription_id=$$(az account show --query id -o tsv) TF_VAR_assistant_client_id=$$(gh variable get ASSISTANT_CLIENT_ID) \
		NETWORK_MODE=$(MODE) ./scripts/infrastructure.sh plan

.PHONY: apply
apply: ## Apply prod via CI & follow: make apply [MODE=enterprise CONFIRM=enterprise]
	./scripts/run-workflow.sh -f action=apply -f network_mode=$(MODE) -f confirm=$(CONFIRM)

.PHONY: demo
demo: ## Gateway demo after apply: teams, token limit (429), no key = no access
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/demo.yml

.PHONY: rag-data
rag-data: ## RAG index: run indexer job inside environment (after apply)
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/rag-data.yml

.PHONY: verify-enterprise
verify-enterprise: ## Enterprise: PaaS private only, gateway path works, Policy denies public
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/verify-enterprise.yml

.PHONY: app-auth
app-auth: ## Assistant sign-in: set Entra redirect URI to current app URL (after apply)
	$(ANSIBLE) $(VENV)/ansible-playbook ansible/app-auth.yml

.PHONY: evals
evals: ## Evals against live app (promptfoo): assistant, RAG facts, refusals, attacks blocked
	@url=$$(az containerapp list -g rg-aigw-prod --query "[0].properties.configuration.ingress.fqdn" -o tsv); \
	test -n "$$url" || { echo "No app - make apply first"; exit 1; }; \
	client=$${ASSISTANT_CLIENT_ID:-$$(gh variable get ASSISTANT_CLIENT_ID)}; \
	APP_URL=https://$$url APP_TOKEN=$$(az account get-access-token --resource "$$client" --query accessToken -o tsv) \
	PROMPTFOO_DISABLE_TELEMETRY=1 PROMPTFOO_DISABLE_UPDATE=1 \
	  promptfoo eval -c evals/promptfooconfig.yaml --no-progress-bar --no-cache --no-write

.PHONY: destroy
destroy: ## Destroy prod via CI & follow
	./scripts/run-workflow.sh -f action=destroy
