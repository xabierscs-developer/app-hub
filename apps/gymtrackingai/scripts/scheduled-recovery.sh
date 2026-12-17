#!/usr/bin/env bash
# Intended for a systemd timer on the Docker host. Configuration is root-owned.
set -euo pipefail
umask 077
stage=${1:-}
operation=${2:-}
case "$stage" in pre|pro) ;; *) exit 2 ;; esac
case "$operation" in backup|registry) ;; *) exit 2 ;; esac

metrics_dir=${TEXTFILE_DIR:-/srv/data/platform/textfile}
metrics="$metrics_dir/gymtrackingai-$stage-$operation.prom"
labels="env=\"$stage\",operation=\"$operation\""
record_status() {
  local result=$1 tmp
  [[ -d "$metrics_dir" ]] || return 0
  tmp=$(mktemp "$metrics_dir/.gymtrackingai.XXXXXX")
  {
    printf 'gymtrackingai_recovery_last_run_ok{%s} %s\n' "$labels" "$((result == 0))"
    if (( result == 0 )); then
      printf 'gymtrackingai_recovery_last_success_timestamp{%s} %s\n' "$labels" "$(date +%s)"
    elif [[ -r "$metrics" ]]; then
      grep '^gymtrackingai_recovery_last_success_timestamp{' "$metrics" || true
    fi
  } > "$tmp"
  chmod 0644 "$tmp"
  mv -f -- "$tmp" "$metrics"
}
trap 'record_status "$?"' EXIT
: "${BACKUP_MOUNT:?Set the external backup mountpoint}"
: "${SUPPRESSIONS_MOUNT:?Set the independent external suppression mountpoint}"
: "${BACKUP_ENCRYPTION_RECIPIENT:?Set the verified public GPG fingerprint}"
dest=$BACKUP_MOUNT
[[ "$operation" != registry ]] || dest=$SUPPRESSIONS_MOUNT
mountpoint -q -- "$dest"
[[ "$(stat -Lc '%d' -- "$BACKUP_MOUNT")" != "$(stat -Lc '%d' -- "$SUPPRESSIONS_MOUNT")" ]]
[[ "$(stat -Lc '%d' -- /srv/data)" != "$(stat -Lc '%d' -- "$dest")" ]]
[[ "$dest" == /* ]]

exec 9>"/run/gymtrackingai-$stage-$operation.lock"
flock -n 9
PG_CONTAINER=$(docker ps -q --filter "label=platform.app=gymtrackingai" \
  --filter "label=platform.env=$stage" --filter "label=platform.component=postgres")
[[ "$PG_CONTAINER" =~ ^[a-f0-9]{12,64}$ ]]
export PG_CONTAINER PGUSER=gymtrackingai PGDATABASE=gymtrackingai BACKUP_ENCRYPTION_RECIPIENT

directory="$dest/gymtrackingai/$stage/$operation"
mkdir -p -- "$directory"
stamp=$(date -u +%Y%m%dT%H%M%SZ)
path="$directory/$operation-$stamp.gpg"
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
"$script_dir/recovery.sh" "$operation" "$path" > "$path.sha256.tmp"
sha256sum --status -c "$path.sha256.tmp"
mv -- "$path.sha256.tmp" "$path.sha256"
days=30
[[ "$operation" != registry ]] || days=32
find "$directory" -maxdepth 1 -type f \
  \( -name "$operation-*.gpg" -o -name "$operation-*.gpg.sha256" \) \
  -mmin "+$((days * 1440))" -delete
echo "GymTrackingAI $stage $operation verified"
