#!/usr/bin/env bash
# Despliegue manual / de emergencia por digest. Uso:
#   deploy.sh <app> <pre|pro> <repo@sha256:digest>...
#   deploy.sh rollback <app> <pre|pro>      (vuelve a la release anterior)
#
# Modo api (defecto): usa la API de administración con el token CI (contrato 1.3.0: deployToken con scope
#   release:<env>): POST /deployments/{app}:{env}/releases, GET de la operación (cabecera Location) y, si hace
#   falta, POST .../rollback. Requiere ADMIN_API_URL (https://<TS_HOSTNAME>/api/administration/v1) y DEPLOY_TOKEN.
#   Idempotency-Key = UUID de sha256(GIT_SHA:env:imagen:DEPLOY_REQUEST_ID); un reintento HTTP no duplica.
#   Rollback: el executor ya revierte solo una release fallida (Operation.rolledBackTo). El script solo pide un
#   rollback explícito si la operación termina en failed SIN rolledBackTo, o si falla el smoke test posterior
#   (SMOKE_URL opcional; en CI el smoke y el rollback los hace el workflow con 'deploy.sh rollback').
# Modo ssh (último recurso, sobre el tailnet): DEPLOY_MODE=ssh DEPLOY_SSH_HOST=user@host
#   [APP_DIR=apps/<dir>] [HUB_PATH=/srv/platform]. Cambia las variables de imagen del .env.<env>,
#   hace `compose up -d --wait` y restaura el .env anterior si falla.
#
# Otras variables: GIT_SHA, GIT_REF, RUN_URL, DEPLOY_REQUEST_ID (identidad de ejecución, opcional),
# OP_TIMEOUT (segundos, defecto 600),
# ROLLBACK_ON_FAILURE=0 para no revertir si falla (defecto 1), LOCK_RETRIES (defecto 30, 409 = operación activa).
set -euo pipefail

action=deploy
if [[ "${1:-}" == "rollback" ]]; then
  action=rollback
  shift
  set -- "${1:-}" "${2:-}" rollback
fi
if (($# < 3)); then
  sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi

app="$1"
env_name="$2"
shift 2
images=("$@")

[[ "$env_name" =~ ^(pre|pro)$ ]] || {
  echo "entorno inválido: $env_name" >&2
  exit 2
}
[[ "$app" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || {
  echo "app inválida: $app" >&2
  exit 2
}
for img in "${images[@]}"; do
  [[ "$action" == "rollback" ]] && break
  [[ "$img" =~ ^[a-z0-9][a-z0-9./_-]*@sha256:[a-f0-9]{64}$ ]] || {
    echo "imagen sin digest inmutable: $img" >&2
    exit 2
  }
done

mode="${DEPLOY_MODE:-api}"
deployment_id="${app}:${env_name}"
git_sha="${GIT_SHA:-${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || true)}}"
git_ref="${GIT_REF:-${GITHUB_REF:-refs/heads/main}}"
op_timeout="${OP_TIMEOUT:-600}"
rollback_on_failure="${ROLLBACK_ON_FAILURE:-1}"
lock_retries="${LOCK_RETRIES:-30}"
run_url="${RUN_URL:-}"
if [[ -z "$run_url" && -n "${GITHUB_SERVER_URL:-}" && -n "${GITHUB_RUN_ID:-}" ]]; then
  run_url="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
fi

log() { echo "[deploy] $*" >&2; }
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Semilla de las Idempotency-Key: sin sha (rollback manual) se usa la hora para no reutilizar una clave antigua
idem_sha="${git_sha:-manual-$(date -u +%s)}"

# Idempotency-Key determinista (formato UUID) a partir de sha + entorno + componente + propósito.
idem_key() {
  local h
  h="$(printf '%s' "$1" | sha256sum | cut -c1-32)"
  printf '%s-%s-4%s-a%s-%s' "${h:0:8}" "${h:8:4}" "${h:13:3}" "${h:17:3}" "${h:20:12}"
}

json_field() { sed -n "s/.*\"$1\" *: *\"\\([^\"]*\\)\".*/\\1/p" | head -n1; }

# ---------------------------------------------------------------- modo API
api_call() {
  # api_call <metodo> <url> <idem-key|-> [cuerpo]; imprime cabeceras+cuerpo separados por línea vacía
  local method="$1" url="$2" key="$3" body="${4:-}"
  local args=(--silent --show-error --max-time 30 --connect-timeout 5 -X "$method"
    -H "Authorization: Bearer ${DEPLOY_TOKEN}" -H 'Accept: application/json'
    --dump-header - --write-out '\n%{http_code}')
  [[ "$key" != "-" ]] && args+=(-H "Idempotency-Key: ${key}")
  if [[ -n "$body" ]]; then
    args+=(-H 'Content-Type: application/json' --data "$body")
  fi
  curl "${args[@]}" "$url"
}

wait_operation() {
  # wait_operation <url-operación>; deja en op_state (succeeded|failed|"") y op_rolled_back (digest|"") el resultado.
  local url="$1" deadline=$((SECONDS + op_timeout)) out
  op_state=""
  op_rolled_back=""
  while ((SECONDS < deadline)); do
    out="$(curl --silent --show-error --max-time 15 -H "Authorization: Bearer ${DEPLOY_TOKEN}" "$url" || true)"
    op_state="$(printf '%s' "$out" | json_field status)"
    log "operación ${url##*/}: ${op_state:-desconocido}"
    case "$op_state" in
      succeeded) return 0 ;;
      failed)
        op_rolled_back="$(printf '%s' "$out" | json_field rolledBackTo)"
        printf '%s\n' "$out" >&2
        return 1
        ;;
    esac
    sleep 5
  done
  op_state=""
  log "timeout esperando la operación"
  return 1
}

post_and_wait() {
  # post_and_wait <ruta> <idem-seed> <cuerpo> [reintentos-409]
  local path="$1" seed="$2" body="$3" retries="${4:-0}" raw code location attempt=0
  op_state=""
  op_rolled_back=""
  while :; do
    raw="$(api_call POST "${ADMIN_API_URL%/}${path}" "$(idem_key "$seed")" "$body")"
    code="$(printf '%s' "$raw" | tail -n1)"
    if [[ "$code" == "409" ]] && ((attempt < retries)); then
      attempt=$((attempt + 1))
      log "operación activa (409), reintento ${attempt}/${retries}"
      sleep 10
      continue
    fi
    break
  done
  if [[ "$code" != "202" && "$code" != "200" ]]; then
    log "la API respondió HTTP ${code}"
    printf '%s\n' "$raw" >&2
    return 1
  fi
  location="$(printf '%s' "$raw" | tr -d '\r' | sed -n 's/^[Ll]ocation: *//p' | head -n1)"
  [[ -n "$location" ]] || {
    log "respuesta sin cabecera Location"
    return 1
  }
  case "$location" in
    http*) ;;
    /api/*) location="${ADMIN_API_URL%%/api/*}${location}" ;;
    *) location="${ADMIN_API_URL%/}${location}" ;;
  esac
  wait_operation "$location"
}

deploy_api() {
  : "${ADMIN_API_URL:?Define ADMIN_API_URL}"
  : "${DEPLOY_TOKEN:?Define DEPLOY_TOKEN}"
  [[ "$git_sha" =~ ^[a-f0-9]{40}$ ]] || {
    echo "GIT_SHA debe ser un sha de 40 caracteres" >&2
    return 2
  }
  local img body rc=0 done_count=0
  for img in "${images[@]}"; do
    body="$(printf '{"image":"%s","gitSha":"%s","ref":"%s"%s}' "$img" "$git_sha" "$git_ref" \
      "${run_url:+,\"runUrl\":\"${run_url}\"}")"
    log "release ${deployment_id} <- ${img}"
    if post_and_wait "/deployments/${deployment_id}/releases" "${git_sha}:${env_name}:${img}:${DEPLOY_REQUEST_ID:-}" "$body" "$lock_retries"; then
      done_count=$((done_count + 1))
    else
      rc=1
      break
    fi
  done
  if ((rc == 0)); then
    log "despliegue correcto (${done_count} componente(s))"
    if [[ -n "${SMOKE_URL:-}" ]] && ! bash "$script_dir/smoke-test.sh" "$SMOKE_URL"; then
      log "smoke test fallido tras el despliegue"
      if [[ "$rollback_on_failure" == "1" ]]; then
        rollback_api smoke || log "rollback fallido o no autorizado: intervención manual necesaria"
      fi
      return 1
    fi
    return 0
  fi

  # El executor revierte por sí mismo una release fallida (Operation.rolledBackTo). Solo hay rollback
  # explícito si la operación terminó en failed SIN rolledBackTo.
  if [[ "$rollback_on_failure" != "1" ]]; then
    log "fallo; rollback automático desactivado"
  elif [[ "$op_state" == "failed" && -n "$op_rolled_back" ]]; then
    log "el executor ya revirtió a ${op_rolled_back}: no se hace rollback explícito"
  elif [[ "$op_state" == "failed" ]]; then
    log "release fallida sin rolledBackTo: rollback explícito de ${deployment_id}"
    rollback_api failed || log "rollback fallido o no autorizado: intervención manual necesaria"
  else
    log "la release no llegó a ejecutarse o su estado es desconocido: no se hace rollback (revisa el panel)"
  fi
  if ((done_count > 0)); then
    log "aviso: ${done_count} componente(s) anterior(es) ya se aplicaron; revisa el estado de ${deployment_id}"
  fi
  return 1
}

# ---------------------------------------------------------------- modo SSH
deploy_ssh() {
  : "${DEPLOY_SSH_HOST:?Define DEPLOY_SSH_HOST}"
  local hub="${HUB_PATH:-/srv/platform}" dir="${APP_DIR:-apps/${app}}"
  log "ssh ${DEPLOY_SSH_HOST}: ${dir} (${env_name})"
  # shellcheck disable=SC2029
  ssh -o BatchMode=yes "$DEPLOY_SSH_HOST" bash -s -- "$hub/$dir" "$env_name" "${images[@]}" <<'REMOTE'
set -euo pipefail
dir="$1" env="$2"
shift 2
cd "$dir"
envfile=".env.${env}"
files=(-f compose.yaml)
[[ "$env" == pre ]] && files+=(-f compose.pre.yaml)
cp -p "$envfile" "${envfile}.bak"
for img in "$@"; do
  repo="${img%@*}"
  var=""
  case "$repo" in
    */spa-libreriapuntoaparte) var=LIBRERIA_SPA_IMAGE ;;
    */libreria-punto-aparte) var=LIBRERIA_API_IMAGE ;;
    */spa-finance) var=FINANCE_SPA_IMAGE ;;
    */mic-finance) var=FINANCE_API_IMAGE ;;
    */mic-appadministration) var=ADMIN_MIC_IMAGE ;;
    */spa-appadministration) var=ADMIN_SPA_IMAGE ;;
    */exec-appadministration) var=ADMIN_EXECUTOR_IMAGE ;;
  esac
  [[ -n "$var" ]] || { echo "repo desconocido: $repo" >&2; exit 2; }
  if grep -q "^${var}=" "$envfile"; then sed -i "s|^${var}=.*|${var}=${img}|" "$envfile"; else echo "${var}=${img}" >>"$envfile"; fi
done
if docker compose --env-file "$envfile" "${files[@]}" pull && docker compose --env-file "$envfile" "${files[@]}" up -d --wait --wait-timeout 300; then
  rm -f "${envfile}.bak"
else
  echo "fallo: restaurando ${envfile}" >&2
  mv "${envfile}.bak" "$envfile"
  docker compose --env-file "$envfile" "${files[@]}" up -d --wait --wait-timeout 300 || true
  exit 1
fi
REMOTE
}

rollback_api() {
  # rollback_api <motivo-corto>: UN rollback a la release anterior (Idempotency-Key distinto por motivo)
  : "${ADMIN_API_URL:?Define ADMIN_API_URL}"
  : "${DEPLOY_TOKEN:?Define DEPLOY_TOKEN}"
  local why="${1:-manual}"
  log "rollback ${deployment_id} a la release anterior (${why})"
  post_and_wait "/deployments/${deployment_id}/rollback" "${idem_sha}:${env_name}:rollback:${why}:${DEPLOY_REQUEST_ID:-}" \
    "$(printf '{"reason":"deploy.sh: %s"}' "$why")" "$lock_retries"
}

if [[ "$action" == "rollback" ]]; then
  [[ "$mode" == "api" ]] || {
    echo "rollback solo disponible en modo api" >&2
    exit 2
  }
  rollback_api "${ROLLBACK_REASON:-smoke}"
  exit $?
fi

case "$mode" in
  api) deploy_api ;;
  ssh) deploy_ssh ;;
  *)
    echo "DEPLOY_MODE inválido: $mode" >&2
    exit 2
    ;;
esac
