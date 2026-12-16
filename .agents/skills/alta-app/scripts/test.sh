#!/usr/bin/env bash
# Desde la raíz de app-hub, pasar la ruta absoluta al JAR 7.28.0.
set -euo pipefail
jar=${1:?Indica el JAR}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
skill=.agents/skills/alta-app
mkdir -p "$work/$skill" "$work/api" "$work/spa"
cp -R "$skill/scripts" "$skill/templates" "$work/$skill/"
cp -R scripts "$work/"
mkdir -p "$work/docs/templates"
cp docs/templates/ci-cd.yaml "$work/docs/templates/"
mkdir "$work/apps"
cp apps/app.schema.json "$work/apps/"
cd "$work"
git init -q
git add docs/templates/ci-cd.yaml
git -c user.email=test@example.com -c user.name=test commit -qm plantilla
tool=$skill/scripts/alta.py
python "$tool" demo init --name Demo --pre 8201 --pro 8202 --api-repo equipo/backend --spa-repo equipo/web
python "$skill/scripts/workflows.py" demo --api api --spa spa
python "$skill/scripts/workflows.py" demo --api api --spa spa
grep -q "hub-ref: $(git rev-parse HEAD)" api/.github/workflows/ci-cd.yaml
grep -q "resolve-source.yaml@$(git rev-parse HEAD)" spa/.github/workflows/ci-cd.yaml
grep -q ghcr.io/equipo/backend api/.github/workflows/ci-cd.yaml
grep -q ghcr.io/equipo/web spa/.github/workflows/ci-cd.yaml
grep -q javascript-typescript spa/.github/workflows/ci-cd.yaml
python scripts/validate-compose.py
python scripts/validate-catalog.py
(
  cd apps/demo
  digest=$(printf '%064d' 0)
  export DEMO_API_IMAGE=ghcr.io/example/api@sha256:$digest
  export DEMO_SPA_IMAGE=ghcr.io/example/spa@sha256:$digest
  docker compose --env-file .env.pre.example -f compose.yaml -f compose.pre.yaml config -q
  docker compose --env-file .env.pro.example -f compose.yaml config -q
)
git add apps/demo/openapi.yaml
git -c user.email=test@example.com -c user.name=test commit -qm demo
generate() {
  python "$tool" demo sync --api api --spa spa --jar "$jar"
}
generate
test -s api/src/main/java/hub/contract/api/HealthApi.java
test -s spa/src/generated/app-hub/apis/HealthApi.ts
cp spa/app-hub-contract.json first.json
generate
cmp first.json spa/app-hub-contract.json
echo '// local' >> spa/src/generated/app-hub/index.ts
if generate; then exit 1; fi
grep -q '// local' spa/src/generated/app-hub/index.ts
