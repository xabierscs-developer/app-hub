#!/usr/bin/env bash
# Restaura un snapshot de restic a un directorio (por defecto NO toca produccion).
# Uso:
#   restore.sh [--repo local|remote] [--snapshot latest|ID] [--target DIR] [--list]
#   restore.sh --load-db CONTENEDOR --dump FICHERO.sql.gz --confirm   # carga un volcado en un contenedor en marcha
set -euo pipefail

CONF="${BACKUP_ENV_FILE:-/etc/platform/restic.env}"
REPO_KIND=local
SNAPSHOT=latest
TARGET=""
LIST=0
LOAD_DB=""
DUMP=""
CONFIRM=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO_KIND="${2:?}"; shift 2 ;;
    --snapshot) SNAPSHOT="${2:?}"; shift 2 ;;
    --target) TARGET="${2:?}"; shift 2 ;;
    --list) LIST=1; shift ;;
    --load-db) LOAD_DB="${2:?}"; shift 2 ;;
    --dump) DUMP="${2:?}"; shift 2 ;;
    --confirm) CONFIRM=1; shift ;;
    *) echo "opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

[[ -r "$CONF" ]] || { echo "falta $CONF" >&2; exit 1; }
set -a
# shellcheck disable=SC1090
. "$CONF"
set +a
: "${RESTIC_PASSWORD_FILE:?}"
export RESTIC_PASSWORD_FILE

case "$REPO_KIND" in
  local) RESTIC_REPOSITORY="${RESTIC_REPOSITORY_LOCAL:-/srv/backups/restic}" ;;
  remote) RESTIC_REPOSITORY="${RESTIC_REPOSITORY_REMOTE:?no hay repo remoto configurado}" ;;
  *) echo "--repo local|remote" >&2; exit 2 ;;
esac
export RESTIC_REPOSITORY

if [[ $LIST -eq 1 ]]; then
  exec restic snapshots --tag platform
fi

if [[ -n "$LOAD_DB" ]]; then
  [[ -r "$DUMP" ]] || { echo "--dump debe ser un fichero legible" >&2; exit 2; }
  env_label="$(docker inspect -f '{{index .Config.Labels "platform.env"}}' "$LOAD_DB")"
  kind="$(docker inspect -f '{{index .Config.Labels "platform.backup"}}' "$LOAD_DB")"
  if [[ "$env_label" == "pro" && $CONFIRM -ne 1 ]]; then
    echo "El destino es PRO y SOBRESCRIBIRA datos. Repite con --confirm tras parar las apps que lo usan." >&2
    exit 3
  fi
  case "$kind" in
    mysql) gunzip -c "$DUMP" | docker exec -i "$LOAD_DB" sh -c 'if [ -n "${MYSQL_ROOT_PASSWORD_FILE:-}" ] && [ -r "$MYSQL_ROOT_PASSWORD_FILE" ]; then MYSQL_PWD="$(cat "$MYSQL_ROOT_PASSWORD_FILE")"; else MYSQL_PWD="${MYSQL_ROOT_PASSWORD:?}"; fi; export MYSQL_PWD; exec mysql -uroot' ;;
    postgres) gunzip -c "$DUMP" | docker exec -i "$LOAD_DB" sh -c 'exec psql -U "${POSTGRES_USER:-postgres}" -v ON_ERROR_STOP=1 postgres' ;;
    *) echo "el contenedor no tiene etiqueta platform.backup=mysql|postgres" >&2; exit 2 ;;
  esac
  echo "Volcado cargado en $LOAD_DB"
  exit 0
fi

TARGET="${TARGET:-/srv/backups/restore-$(date +%Y%m%d-%H%M%S)}"
umask 077
mkdir -p "$TARGET"
restic restore "$SNAPSHOT" --tag platform --target "$TARGET"
echo "Restaurado en $TARGET"
echo "Volcados: $(find "$TARGET" -name '*.sql.gz' | tr '\n' ' ')"
