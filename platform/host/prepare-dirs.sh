#!/usr/bin/env bash
# Crea (idempotente) los directorios de datos con los propietarios que esperan los contenedores.
# Ejecutar como root. Uso: prepare-dirs.sh [--srv /srv] [--envs "pro pre"]
#
#   /srv/data/<env>/libreria/mysql                 999:999     (usuario mysql de la imagen mysql:8.4)
#   /srv/data/<env>/libreria/backups               10001:10001 (usuario de la API libreria)
#   /srv/data/<env>/finance/mysql                  999:999     (usuario mysql de la imagen mysql:8.4)
#   /srv/data/<env>/finance/backups                10001:10001 (usuario de la API finance)
#   /srv/data/platform/appadministration           10001:10001 (mic: usuarios, auditoria, historial)
#   /srv/data/platform/executor                    10002:10002 (executor: estado)
#   /srv/data/platform/prometheus-targets          root, 0755  (file_sd; lo lee Prometheus como 65534)
#   /srv/data/platform/textfile                    root, 0755  (metricas .prom de backup; las lee node_exporter como 65534)
# Los secretos (/srv/secrets) los gestiona platform/secrets/secrets-sync.sh.
set -euo pipefail

SRV=/srv
ENVS="pro pre"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --srv) SRV="${2:?}"; shift 2 ;;
    --envs) ENVS="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

[[ $EUID -eq 0 ]] || { echo "ejecuta como root" >&2; exit 1; }

mk() { # modo uid:gid ruta
  install -d -m "$1" -o "${2%%:*}" -g "${2##*:}" "$3"
}

mk 0750 0:0 "$SRV/data"
mk 0750 0:0 "$SRV/data/platform"
for env_name in $ENVS; do
  [[ "$env_name" =~ ^(pro|pre)$ ]] || { echo "entorno invalido: $env_name" >&2; exit 2; }
  mk 0750 0:0 "$SRV/data/$env_name"
  mk 0750 0:0 "$SRV/data/$env_name/libreria"
  mk 0750 999:999 "$SRV/data/$env_name/libreria/mysql"
  mk 0750 10001:10001 "$SRV/data/$env_name/libreria/backups"
  mk 0750 0:0 "$SRV/data/$env_name/finance"
  mk 0750 999:999 "$SRV/data/$env_name/finance/mysql"
  mk 0750 10001:10001 "$SRV/data/$env_name/finance/backups"
done
mk 0750 10001:10001 "$SRV/data/platform/appadministration"
mk 0750 10002:10002 "$SRV/data/platform/executor"
mk 0755 0:0 "$SRV/data/platform/prometheus-targets"
mk 0755 0:0 "$SRV/data/platform/textfile"   # node_exporter (nobody) lee backup.prom / restore_test.prom

echo "[prepare-dirs] OK en $SRV/data (${ENVS})"
