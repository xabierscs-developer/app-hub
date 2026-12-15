# Tareas habituales. Requiere Docker (Compose v2.24+). En Windows usa Git Bash/WSL.
APP    ?= libreria-punto-aparte
APPDIR  = apps/$(APP)
PRE     = docker compose --project-directory $(APPDIR) --env-file $(APPDIR)/.env.pre -f $(APPDIR)/compose.yaml -f $(APPDIR)/compose.pre.yaml
PRO     = docker compose --project-directory $(APPDIR) --env-file $(APPDIR)/.env.pro -f $(APPDIR)/compose.yaml
SERVICE ?=

# Variables ficticias solo para validar la sintaxis de Compose
DUMMY_DIGEST := sha256:0000000000000000000000000000000000000000000000000000000000000000
VALIDATE_ENV  = APP_PUBLIC_URL=https://fitness.example.com GYM_API_IMAGE=ghcr.io/x/gapi@$(DUMMY_DIGEST) GYM_SPA_IMAGE=ghcr.io/x/gspa@$(DUMMY_DIGEST) \
  LIBRERIA_API_IMAGE=ghcr.io/x/api@$(DUMMY_DIGEST) LIBRERIA_SPA_IMAGE=ghcr.io/x/spa@$(DUMMY_DIGEST) \
  FINANCE_API_IMAGE=ghcr.io/x/fapi@$(DUMMY_DIGEST) FINANCE_SPA_IMAGE=ghcr.io/x/fspa@$(DUMMY_DIGEST) \
  FINANCE_ORIGIN=https://finance.example.com FINANCE_ADMIN_EMAIL=admin@example.com \
  ADMIN_MIC_IMAGE=ghcr.io/x/mic@$(DUMMY_DIGEST) ADMIN_SPA_IMAGE=ghcr.io/x/aspa@$(DUMMY_DIGEST) \
  ADMIN_EXECUTOR_IMAGE=ghcr.io/x/exec@$(DUMMY_DIGEST) APPHUB_HOST_PATH=/srv/platform \
  ADMIN_ORIGIN=https://admin.example.com DOCKER_GID=999

.PHONY: help validate validate-compose validate-catalog validate-openapi lint shellcheck actionlint yamllint up-pro up-pre down-pre logs ps

help:
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*## /\t/'

validate: validate-openapi validate-compose validate-catalog lint ## Todas las validaciones

validate-openapi: ## OpenAPI de plataforma, libreria y finance
	docker run --rm -v "$(CURDIR):/w" -w /w python:3.12-slim sh -c \
	"pip install -q openapi-spec-validator==0.7.2 && python -m openapi_spec_validator platform/openapi.yaml && python -m openapi_spec_validator apps/libreria-punto-aparte/openapi.yaml && python -m openapi_spec_validator apps/finance/openapi.yaml && python -m openapi_spec_validator apps/gymtrackingai/openapi.yaml"

validate-compose: ## docker compose config en PRO y PRE
	$(VALIDATE_ENV) ENV=pro docker compose -f apps/libreria-punto-aparte/compose.yaml config --quiet
	$(VALIDATE_ENV) ENV=pre docker compose -f apps/libreria-punto-aparte/compose.yaml -f apps/libreria-punto-aparte/compose.pre.yaml config --quiet
	$(VALIDATE_ENV) ENV=pro docker compose -f apps/finance/compose.yaml config --quiet
	$(VALIDATE_ENV) ENV=pre docker compose -f apps/finance/compose.yaml -f apps/finance/compose.pre.yaml config --quiet
	$(VALIDATE_ENV) docker compose -f apps/appadministration/compose.yaml config --quiet

	$(VALIDATE_ENV) ENV=pro docker compose -f apps/gymtrackingai/compose.yaml config --quiet
	$(VALIDATE_ENV) ENV=pre docker compose -f apps/gymtrackingai/compose.yaml -f apps/gymtrackingai/compose.pre.yaml config --quiet
	docker compose -f apps/gymtrackingai/compose.dev.yaml config --quiet

validate-catalog: ## app.yaml contra apps/app.schema.json
	docker run --rm -v "$(CURDIR):/w" -w /w python:3.12-slim sh -c \
	"pip install -q pyyaml jsonschema && python scripts/validate-catalog.py"

lint: shellcheck actionlint yamllint ## shellcheck + actionlint + yamllint

shellcheck:
	docker run --rm -v "$(CURDIR):/mnt" -w /mnt koalaman/shellcheck:stable -x scripts/*.sh platform/host/*.sh platform/backup/*.sh platform/secrets/*.sh

actionlint:
	docker run --rm -v "$(CURDIR):/repo" -w /repo rhysd/actionlint:latest -color

yamllint:
	docker run --rm -v "$(CURDIR):/data" cytopia/yamllint:latest -c .yamllint.yaml .github apps docs/templates

up-pro: ## Levanta PRO de APP (necesita .env.pro)
	$(PRO) up -d --wait

up-pre: ## Levanta PRE de APP (necesita .env.pre)
	$(PRE) up -d --wait

down-pre: ## Detiene PRE conservando datos
	$(PRE) stop

logs: ## Logs de PRO (ENV=pre para PRE; SERVICE=app)
	$(if $(filter pre,$(ENV)),$(PRE),$(PRO)) logs -f --tail=200 $(SERVICE)

ps: ## Estado de PRO y PRE
	-$(PRO) ps
	-$(PRE) ps
