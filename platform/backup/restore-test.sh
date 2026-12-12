#!/usr/bin/env bash
# Prueba de restauracion: restaura el ultimo snapshot en un directorio temporal, levanta una BD
# desechable en una red interna aislada (como PRE: limitada, sin salida) y valida los volcados.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${BACKUP_ENV_FILE:-/etc/platform/restic.env}"
set -a
# shellcheck disable=SC1090
. "$CONF"
set +a
: "${TEXTFILE_DIR:=/srv/data/platform/textfile}"
: "${RESTORE_TEST_MYSQL_IMAGE:=mysql:8.4}"
: "${RESTORE_TEST_POSTGRES_IMAGE:=postgres:17}"
: "${RESTORE_TEST_CGROUP_PARENT:=pre.slice}"

work="$(mktemp -d /srv/backups/restore-test.XXXXXX)"
net="restore-test-$$"
containers=()
ok=0

cleanup() {
  for c in "${containers[@]}"; do docker rm -f "$c" >/dev/null 2>&1 || true; done
  docker network rm "$net" >/dev/null 2>&1 || true
  rm -rf "$work"
  if [[ -d "$TEXTFILE_DIR" ]]; then
    tmp="$(mktemp "$TEXTFILE_DIR/.restoretest.XXXXXX")"
    {
      echo "# TYPE restore_test_last_run_status gauge"
      echo "restore_test_last_run_status $ok"
      if [[ $ok -eq 1 ]]; then
        echo "# TYPE restore_test_last_success_timestamp gauge"
        echo "restore_test_last_success_timestamp $(date +%s)"
      elif [[ -r "$TEXTFILE_DIR/restore_test.prom" ]]; then
        grep -E '^(# TYPE )?restore_test_last_success_timestamp' "$TEXTFILE_DIR/restore_test.prom" || true
      fi
    } > "$tmp"
    chmod 0644 "$tmp"
    mv "$tmp" "$TEXTFILE_DIR/restore_test.prom"
  fi
}
trap cleanup EXIT

"$HERE/restore.sh" --target "$work" >/dev/null
shopt -s nullglob globstar
dumps=("$work"/**/*.sql.gz)
[[ ${#dumps[@]} -gt 0 ]] || { echo "el snapshot no contiene volcados" >&2; exit 1; }

docker network create --internal --label platform.env=pre "$net" >/dev/null
pw="$(head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"

for dump in "${dumps[@]}"; do
  base="$(basename "$dump")"
  kind="${base%%-*}"
  cname="restore-test-$kind-$$"
  containers+=("$cname")
  echo "[restore-test] $base -> $kind"
  case "$kind" in
    mysql)
      docker run -d --name "$cname" --network "$net" --label platform.env=pre \
        --cgroup-parent "$RESTORE_TEST_CGROUP_PARENT" --memory 768m --cap-drop ALL --cap-add CHOWN --cap-add SETUID --cap-add SETGID --cap-add DAC_OVERRIDE \
        -e MYSQL_ROOT_PASSWORD="$pw" "$RESTORE_TEST_MYSQL_IMAGE" >/dev/null
      # `mysqladmin ping` responde 0 tambien con el servidor temporal de la inicializacion (acceso denegado incluido): se
      # espera a una consulta autenticada con la contrasena final, que solo funciona cuando arranca el servidor definitivo
      ready=0
      for _ in $(seq 1 90); do
        docker exec -e MYSQL_PWD="$pw" "$cname" mysql -uroot -N -e "SELECT 1" >/dev/null 2>&1 && { ready=1; break; }; sleep 2
      done
      [[ $ready -eq 1 ]] || { echo "MySQL de prueba no llego a estar listo" >&2; exit 1; }
      gunzip -c "$dump" | docker exec -i -e MYSQL_PWD="$pw" "$cname" mysql -uroot
      n="$(docker exec -e MYSQL_PWD="$pw" "$cname" mysql -uroot -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema NOT IN ('mysql','sys','information_schema','performance_schema')")"
      ;;
    postgres)
      docker run -d --name "$cname" --network "$net" --label platform.env=pre \
        --cgroup-parent "$RESTORE_TEST_CGROUP_PARENT" --memory 768m --cap-drop ALL --cap-add CHOWN --cap-add SETUID --cap-add SETGID --cap-add DAC_OVERRIDE --cap-add FOWNER \
        -e POSTGRES_PASSWORD="$pw" "$RESTORE_TEST_POSTGRES_IMAGE" >/dev/null
      for _ in $(seq 1 60); do docker exec "$cname" pg_isready -U postgres >/dev/null 2>&1 && break; sleep 2; done
      gunzip -c "$dump" | docker exec -i "$cname" psql -U postgres -q -v ON_ERROR_STOP=0 postgres >/dev/null
      n="$(docker exec "$cname" psql -U postgres -At -c "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema NOT IN ('pg_catalog','information_schema')")"
      ;;
    *) echo "tipo no soportado: $kind" >&2; exit 1 ;;
  esac
  echo "[restore-test] $base: $n tablas de usuario"
  [[ "${n:-0}" -gt 0 ]] || { echo "restauracion sin tablas: FALLO" >&2; exit 1; }
done
ok=1
echo "[restore-test] OK"
