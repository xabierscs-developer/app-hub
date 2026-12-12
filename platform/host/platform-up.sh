#!/usr/bin/env bash
# Levanta/para la plataforma: redes, monitorizacion, edge y apps PRO. PRE NUNCA se arranca aqui.
# Uso: platform-up {start|stop|status}
set -euo pipefail

ENV_FILE="${PLATFORM_ENV_FILE:-/etc/platform/platform.env}"
[[ -r "$ENV_FILE" ]] || { echo "no se puede leer $ENV_FILE" >&2; exit 1; }
set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

ROOT="${PLATFORM_ROOT:-/srv/platform}"
# Ganchos opcionales (solo simulacion/pruebas; en produccion no se definen): raiz alterna del catalogo de apps y
# directorio alterno del edge. Ver platform/host/wsl-sim/README.md
APPS_ROOT="${PLATFORM_APPS_ROOT:-$ROOT}"
# Overrides de imagen escritos por el executor tras un release (EXECUTOR_STATE_DIR/images/<proyecto>.env)
EXECUTOR_STATE="${EXECUTOR_STATE_DIR:-/srv/data/platform/executor}"
ACTION="${1:-start}"

compose_platform() { # directorio args...
  local dir="$1" path; shift
  path="$ROOT/platform/$dir"
  [[ "$dir" == edge && -n "${PLATFORM_EDGE_DIR:-}" ]] && path="$PLATFORM_EDGE_DIR"
  docker compose --project-directory "$path" -f "$path/compose.yaml" \
    --env-file "$ENV_FILE" "$@"
}

compose_app() { # directorio proyecto args...
  local dir="$1" proj="$2"; shift 2
  local env_file="$APPS_ROOT/apps/$dir/.env.pro"
  [[ -r "/srv/secrets/pro/$dir/.env" ]] && env_file="/srv/secrets/pro/$dir/.env"
  local args=(-p "$proj" --project-directory "$APPS_ROOT/apps/$dir" -f "$APPS_ROOT/apps/$dir/compose.yaml")
  [[ -r "$env_file" ]] && args+=(--env-file "$env_file")
  # Misma precedencia que el executor: el override de imagenes del ultimo release gana sobre el envFile
  [[ -r "$EXECUTOR_STATE/images/$proj.env" ]] && args+=(--env-file "$EXECUTOR_STATE/images/$proj.env")
  # platform.env se exporta al entorno y SECRETS_DIR/DATA_DIR (rutas de la plataforma: /srv/secrets/platform, /srv/data/platform)
  # tienen precedencia sobre el --env-file de la app (/srv/secrets, /srv/data): se quitan para que cada app use los suyos.
  env -u SECRETS_DIR -u DATA_DIR docker compose "${args[@]}" "$@"
}

wait_tailscale() {
  [[ "${TAILSCALE_IP:-}" == 127.* ]] && return 0   # simulacion: sin tailnet
  local i
  for i in $(seq 1 60); do
    [[ "$(ip -4 -o addr show tailscale0 2>/dev/null)" == *" ${TAILSCALE_IP:-none}/"* ]] && return 0
    sleep 2
  done
  echo "aviso: tailscale0 sin ${TAILSCALE_IP:-IP}; Caddy no podra publicar en la tailnet" >&2
  return 1
}

case "$ACTION" in
  start)
    wait_tailscale || true
    for n in edge plat; do
      docker network inspect "$n" >/dev/null 2>&1 || docker network create "$n" >/dev/null
    done
    compose_platform monitoring up -d --remove-orphans
    for entry in ${PRO_APPS:-}; do
      compose_app "${entry%%:*}" "${entry##*:}" up -d --remove-orphans
    done
    compose_platform edge up -d --remove-orphans
    ;;
  stop)
    compose_platform edge stop
    for entry in ${PRO_APPS:-}; do
      compose_app "${entry%%:*}" "${entry##*:}" stop
    done
    compose_platform monitoring stop
    ;;
  status)
    docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Label "platform.env"}}'
    ;;
  *)
    echo "uso: $0 {start|stop|status}" >&2
    exit 2
    ;;
esac
