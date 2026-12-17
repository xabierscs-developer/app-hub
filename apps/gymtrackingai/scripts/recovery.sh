#!/usr/bin/env bash
# Run only from a trusted operator host. Archives and recipients must be authenticated independently.
set -euo pipefail
umask 077
: "${PG_CONTAINER:?Specify the PostgreSQL container}" "${PGDATABASE:?}" "${PGUSER:?}"
dir=$(cd -- "$(dirname -- "$0")" && pwd)
db=(docker exec -i -e "PGDATABASE=$PGDATABASE" -e "PGUSER=$PGUSER" "$PG_CONTAINER")
sql=("${db[@]}" psql -X -Atq -v ON_ERROR_STOP=1)
encrypt() {
  local recipient=${BACKUP_ENCRYPTION_RECIPIENT:?Set the verified GPG fingerprint}
  [[ $recipient =~ ^[[:xdigit:]]{40}$ ]] || exit 2
  gpg --batch --trust-model always --encrypt --recipient "$recipient"
}
decrypt() { gpg --batch --decrypt -- "$1"; }
case ${1:-} in
  backup|registry)
    [[ $# == 2 && ! -e $2 ]] || exit 2
    tmp=$(mktemp "$2.XXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    if [[ $1 == backup ]]; then
      "${db[@]}" pg_dump -Fc --no-owner --no-acl --exclude-table-data=public.export_jobs \
        --exclude-table-data=public.spring_session --exclude-table-data=public.spring_session_attributes | encrypt > "$tmp"
    else
      "${sql[@]}" -c 'COPY (SELECT user_id,requested_at FROM suppressions ORDER BY user_id) TO STDOUT WITH CSV HEADER' | encrypt > "$tmp"
    fi
    ln -- "$tmp" "$2"
    sha256sum -- "$2"
    ;;
  restore)
    [[ $# == 3 && $PGDATABASE =~ ^gym_restore_[a-z0-9_]+$ ]] || exit 2
    [[ -s $2 && -s $3 && ${ISOLATED_TARGET:-} == "$PG_CONTAINER/$PGDATABASE" ]] || exit 2
    [[ $(docker inspect --type container --format '{{.HostConfig.NetworkMode}}' "$PG_CONTAINER") == none ]] || {
      echo 'Restore requires a PostgreSQL container with --network none.' >&2
      exit 2
    }
    [[ $("${sql[@]}" -c "SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace") == 0 ]] || exit 1
    # Verify both encrypted streams before making any change. Never open this DB on a failure.
    decrypt "$2" >/dev/null
    decrypt "$3" >/dev/null
    decrypt "$2" | "${db[@]}" pg_restore --no-owner --no-acl --exit-on-error --single-transaction -d "$PGDATABASE"
    decrypt "$3" | "${db[@]}" sh -ec '
      umask 077
      f=$(mktemp /dev/shm/registry.XXXXXX)
      trap "rm -f -- $f" EXIT
      cat > "$f"
      sh -c "$1" sh replay "$f"
    ' sh "$(cat "$dir/suppressions.sh")"
    "${sql[@]}" -c "SELECT count(*) AS applied_migrations FROM flyway_schema_history WHERE success"
    echo 'Restore complete. Keep isolated pending operator review.'
    ;;
  *) echo "usage: $0 backup|registry NEW_FILE.gpg | restore DB.gpg LATEST_REGISTRY.gpg" >&2; exit 2 ;;
esac
