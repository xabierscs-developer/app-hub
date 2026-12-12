#!/usr/bin/env bash
# Espera a que algo esté sano.
#   wait-healthy.sh <url> [timeout_s=120] [interval_s=3]      -> HTTP 2xx
#   wait-healthy.sh --api <deployment-id> [timeout_s] [interval_s]
#       -> GET $ADMIN_API_URL/deployments/<id>/health == healthy (requiere ADMIN_API_URL y DEPLOY_TOKEN)
set -euo pipefail

usage() {
  sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

mode=url
if [[ "${1:-}" == "--api" ]]; then
  mode=api
  shift
fi
target="${1:-}"
[[ -n "$target" ]] || usage
timeout_s="${2:-120}"
interval_s="${3:-3}"

curl_opts=(--silent --show-error --location --max-time 10 --connect-timeout 5)
deadline=$((SECONDS + timeout_s))

if [[ "$mode" == "api" ]]; then
  : "${ADMIN_API_URL:?Define ADMIN_API_URL}"
  : "${DEPLOY_TOKEN:?Define DEPLOY_TOKEN}"
  url="${ADMIN_API_URL%/}/deployments/${target}/health"
  while ((SECONDS < deadline)); do
    status="$(curl "${curl_opts[@]}" -H "Authorization: Bearer ${DEPLOY_TOKEN}" "$url" 2>/dev/null |
      sed -n 's/.*"status" *: *"\([a-z]*\)".*/\1/p' | head -n1 || true)"
    echo "[wait-healthy] ${target}: ${status:-sin respuesta}"
    if [[ "$status" == "healthy" ]]; then
      exit 0
    fi
    sleep "$interval_s"
  done
  echo "[wait-healthy] timeout esperando salud de ${target}" >&2
  exit 1
fi

while ((SECONDS < deadline)); do
  code="$(curl "${curl_opts[@]}" --output /dev/null --write-out '%{http_code}' "$target" 2>/dev/null || true)"
  echo "[wait-healthy] ${target}: HTTP ${code:-000}"
  if [[ "$code" =~ ^2[0-9][0-9]$ ]]; then
    exit 0
  fi
  sleep "$interval_s"
done
echo "[wait-healthy] timeout esperando ${target}" >&2
exit 1
