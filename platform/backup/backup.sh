#!/usr/bin/env bash
# Backup de PRO: volcados logicos consistentes (MySQL/Postgres etiquetados) + datos + restic
# (repo local y, opcionalmente, un segundo destino remoto). Cifrado por defecto (restic).
#
# Contenedores a respaldar: etiqueta  platform.env=pro  y  platform.backup=mysql|postgres
set -euo pipefail

CONF="${BACKUP_ENV_FILE:-/etc/platform/restic.env}"
[[ -r "$CONF" ]] || { echo "falta $CONF (ver restic.env.example)" >&2; exit 1; }
set -a
# shellcheck disable=SC1090
. "$CONF"
set +a

: "${RESTIC_REPOSITORY_LOCAL:=/srv/backups/restic}"
: "${RESTIC_PASSWORD_FILE:?define RESTIC_PASSWORD_FILE}"
: "${BACKUP_STAGING:=/srv/backups/staging}"
: "${BACKUP_PATHS:=/srv/data/pro /srv/data/platform/appadministration /etc/platform}"
: "${BACKUP_EXCLUDES:=/srv/data/pro/*/db /srv/data/pro/*/mysql /srv/data/pro/*/postgres}"
: "${BACKUP_ENV_LABEL:=pro}"
: "${KEEP_DAILY:=7}" "${KEEP_WEEKLY:=4}" "${KEEP_MONTHLY:=12}"
: "${CHECK_SUBSET:=5%}"
: "${TEXTFILE_DIR:=/srv/data/platform/textfile}"
export RESTIC_PASSWORD_FILE

LOCK=/run/platform-backup.lock
exec 9>"$LOCK"
flock -n 9 || { echo "otro backup en curso" >&2; exit 1; }

start="$(date +%s)"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
stage="$BACKUP_STAGING/$stamp"
status=1

write_metrics() {
  [[ -d "$TEXTFILE_DIR" ]] || return 0
  local tmp now
  now="$(date +%s)"
  tmp="$(mktemp "$TEXTFILE_DIR/.backup.XXXXXX")"
  {
    echo "# TYPE backup_last_run_status gauge"
    echo "backup_last_run_status $((status == 0 ? 1 : 0))"
    echo "# TYPE backup_last_duration_seconds gauge"
    echo "backup_last_duration_seconds $((now - start))"
    if [[ $status -eq 0 ]]; then
      echo "# TYPE backup_last_success_timestamp gauge"
      echo "backup_last_success_timestamp $now"
    fi
  } > "$tmp"
  # Conserva el ultimo exito si esta ejecucion falla
  if [[ $status -ne 0 && -r "$TEXTFILE_DIR/backup.prom" ]]; then
    grep -E '^(# TYPE )?backup_last_success_timestamp' "$TEXTFILE_DIR/backup.prom" >> "$tmp" || true
  fi
  chmod 0644 "$tmp"
  mv "$tmp" "$TEXTFILE_DIR/backup.prom"
}

cleanup() {
  rm -rf "$stage"
  write_metrics
}
trap cleanup EXIT

umask 077
mkdir -p "$stage"

# Credenciales: se leen DENTRO del contenedor desde el secreto montado (MYSQL_ROOT_PASSWORD_FILE /
# POSTGRES_PASSWORD_FILE, p. ej. /run/secrets/db_root_password) y, si no existe, de la variable
# (MYSQL_ROOT_PASSWORD / POSTGRES_PASSWORD). El fichero debe ser legible por el usuario del contenedor.
# shellcheck disable=SC2016  # los $ se expanden dentro del contenedor, no aqui
MYSQL_DUMP_CMD='
pw=""
if [ -n "${MYSQL_ROOT_PASSWORD_FILE:-}" ] && [ -r "$MYSQL_ROOT_PASSWORD_FILE" ]; then pw="$(cat "$MYSQL_ROOT_PASSWORD_FILE")"; else pw="${MYSQL_ROOT_PASSWORD:-}"; fi
[ -n "$pw" ] || { echo "sin contrasena root (MYSQL_ROOT_PASSWORD_FILE legible o MYSQL_ROOT_PASSWORD)" >&2; exit 1; }
MYSQL_PWD="$pw" exec mysqldump -uroot --single-transaction --quick --routines --events --triggers --all-databases'
# shellcheck disable=SC2016
POSTGRES_DUMP_CMD='
if [ -n "${POSTGRES_PASSWORD_FILE:-}" ] && [ -r "$POSTGRES_PASSWORD_FILE" ]; then PGPASSWORD="$(cat "$POSTGRES_PASSWORD_FILE")"; export PGPASSWORD
elif [ -n "${POSTGRES_PASSWORD:-}" ]; then PGPASSWORD="$POSTGRES_PASSWORD"; export PGPASSWORD; fi
exec pg_dumpall -U "${POSTGRES_USER:-postgres}" --clean --if-exists'

dump_container() {
  local id="$1" kind="$2" name out
  name="$(docker inspect -f '{{.Name}}' "$id")"; name="${name#/}"
  out="$stage/$kind-$name.sql.gz"
  echo "[backup] volcado $kind de $name"
  case "$kind" in
    mysql) docker exec "$id" sh -c "$MYSQL_DUMP_CMD" | gzip --rsyncable > "$out" ;;
    postgres) docker exec "$id" sh -c "$POSTGRES_DUMP_CMD" | gzip --rsyncable > "$out" ;;
    *) echo "tipo desconocido: $kind" >&2; return 1 ;;
  esac
  # Un volcado vacio o truncado debe fallar el backup (pipefail cubre el fallo de docker exec)
  gzip -t "$out"
  [[ "$(stat -c %s "$out")" -gt 100 ]] || { echo "volcado sospechosamente pequeno: $out" >&2; return 1; }
}

# Descubrimiento por etiquetas: platform.env=<env> y platform.backup=mysql|postgres
dumped=0
for kind in mysql postgres; do
  mapfile -t dbs < <(docker ps -q --filter "label=platform.env=$BACKUP_ENV_LABEL" --filter "label=platform.backup=$kind")
  for id in "${dbs[@]}"; do
    [[ -n "$id" ]] || continue
    dump_container "$id" "$kind"
    dumped=$((dumped + 1))
  done
done
if [[ $dumped -eq 0 && "${BACKUP_ALLOW_NO_DB:-0}" != "1" ]]; then
  echo "ningun contenedor con platform.env=$BACKUP_ENV_LABEL y platform.backup=mysql|postgres en marcha (BACKUP_ALLOW_NO_DB=1 para permitirlo)" >&2
  exit 1
fi
cat > "$stage/MANIFEST.txt" <<EOF
timestamp=$stamp
host=$(hostname)
dumps=$(find "$stage" -name '*.sql.gz' -printf '%f ' )
EOF

excludes=()
for e in $BACKUP_EXCLUDES; do excludes+=(--exclude "$e"); done
# shellcheck disable=SC2206
paths=($BACKUP_PATHS)

run_repo() { # repo
  local repo="$1"
  export RESTIC_REPOSITORY="$repo"
  restic cat config >/dev/null 2>&1 || restic init
  restic backup --tag platform --tag "$BACKUP_ENV_LABEL" --host "$(hostname)" "${excludes[@]}" "$stage" "${paths[@]}"
  restic forget --tag platform --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY" --keep-monthly "$KEEP_MONTHLY" --prune
  restic check --read-data-subset="$CHECK_SUBSET"
}

mkdir -p "$RESTIC_REPOSITORY_LOCAL"
run_repo "$RESTIC_REPOSITORY_LOCAL"

if [[ -n "${RESTIC_REPOSITORY_REMOTE:-}" ]]; then
  # Credenciales del remoto (AWS_*/B2_*/...) ya exportadas por restic.env
  echo "[backup] segundo destino remoto"
  run_repo "$RESTIC_REPOSITORY_REMOTE"
fi

status=0
echo "[backup] OK en $(( $(date +%s) - start ))s"
