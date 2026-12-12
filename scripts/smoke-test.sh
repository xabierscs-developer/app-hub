#!/usr/bin/env bash
# Smoke test HTTP de un despliegue.
#   smoke-test.sh <base-url>
# Variables:
#   SMOKE_PATHS     rutas a comprobar separadas por espacios (defecto "/")
#   SMOKE_EXPECT    código HTTP esperado (defecto 200)
#   SMOKE_RETRIES   reintentos por ruta (defecto 5), SMOKE_DELAY segundos entre ellos (defecto 3)
#   SMOKE_HEADERS   cabeceras extra "Nombre: valor" separadas por saltos de línea (p. ej. Authorization)
set -euo pipefail

base="${1:-}"
if [[ -z "$base" ]]; then
  echo "uso: smoke-test.sh <base-url>" >&2
  exit 2
fi
base="${base%/}"
paths="${SMOKE_PATHS:-/}"
expect="${SMOKE_EXPECT:-200}"
retries="${SMOKE_RETRIES:-5}"
delay="${SMOKE_DELAY:-3}"

header_args=()
while IFS= read -r line; do
  [[ -n "$line" ]] && header_args+=(-H "$line")
done <<<"${SMOKE_HEADERS:-}"

failed=0
for path in $paths; do
  ok=0
  code=000
  for ((i = 1; i <= retries; i++)); do
    code="$(curl --silent --show-error --location --max-time 15 --connect-timeout 5 \
      --output /dev/null --write-out '%{http_code}' "${header_args[@]}" "${base}${path}" 2>/dev/null || true)"
    if [[ "$code" == "$expect" ]]; then
      ok=1
      break
    fi
    sleep "$delay"
  done
  if ((ok)); then
    echo "OK   ${base}${path} -> ${code}"
  else
    echo "FAIL ${base}${path} -> ${code} (esperado ${expect})" >&2
    failed=1
  fi
done
exit "$failed"
