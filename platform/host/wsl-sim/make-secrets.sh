#!/usr/bin/env bash
# Simulacion WSL2: crea un repo de secretos de PRUEBA (SOPS + age, valores aleatorios) FUERA de cualquier repo git y lo
# sincroniza con platform/secrets/secrets-sync.sh. Idempotente: si el repo ya existe, no regenera valores.
# Uso: make-secrets.sh [--repo /root/app-hub-secrets] [--creds-out FICHERO]   (como root)
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
REPO=/root/app-hub-secrets
CREDS=/root/lab-credentials.txt
HUB="${PLATFORM_ROOT:-/srv/platform}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO="${2:?}"; shift 2 ;;
    --creds-out) CREDS="${2:?}"; shift 2 ;;
    *) echo "opcion desconocida: $1" >&2; exit 2 ;;
  esac
done
KEYS="${SOPS_AGE_KEY_FILE:-/root/.config/sops/age/keys.txt}"
[[ -r "$KEYS" ]] || { echo "falta la clave age $KEYS" >&2; exit 1; }
PUB="$(age-keygen -y "$KEYS")"
GEN="$HUB/platform/secrets/gen-secret.sh"

put() { # env app key valor
  local dir="$REPO/$1/$2" f="$REPO/$1/$2/$3.sops.yaml"
  install -d -m 0700 "$dir"
  [[ -e "$f" ]] && return 0
  # shellcheck disable=SC2094  # sops lee /dev/stdin; $f solo es el nombre logico para las reglas de creacion
  printf '%s: "%s"\n' "$3" "$4" | sops --encrypt --age "$PUB" --input-type yaml --output-type yaml --filename-override "$f" /dev/stdin > "$f"
}
meta() { # env app archivo contenido
  printf '%s\n' "$4" > "$REPO/$1/$2/$3"
}
val() { # env app key bytes -> valor existente o nuevo
  local f="$REPO/$1/$2/$3.sops.yaml"
  if [[ -e "$f" ]]; then sops -d --output-type json "$f" | jq -r --arg k "$3" '.[$k]'; else "$GEN" -n "${4:-32}" | tr -d '\n'; fi
}

umask 077
install -d -m 0700 "$REPO"

ADMIN_PW="$(val pro appadministration admin_password 24)"
EXEC_TOKEN="$(val pro appadministration executor_token 40)"
SECRET_KEY="$(val pro appadministration admin_secret_key 48)"
WEBHOOK="$(val pro appadministration webhook_secret 40)"
put pro appadministration admin_password "$ADMIN_PW"
put pro appadministration executor_token "$EXEC_TOKEN"
put pro appadministration admin_secret_key "$SECRET_KEY"
put pro appadministration webhook_secret "$WEBHOOK"
# El registro local de la simulacion no autentica, pero el executor exige "usuario:token" y hace docker login
put pro appadministration ghcr_readonly "lab:sim-token-not-a-real-credential"
meta pro appadministration .owner "10001:10002"; meta pro appadministration .mode 0440

PRO_DB="$(val pro libreria db_password 24)"; PRO_ROOT="$(val pro libreria db_root_password 24)"
put pro libreria db_password "$PRO_DB"; put pro libreria db_root_password "$PRO_ROOT"
meta pro libreria .owner "999:10001"; meta pro libreria .mode 0440
PRE_DB="$(val pre libreria db_password 24)"; PRE_ROOT="$(val pre libreria db_root_password 24)"
put pre libreria db_password "$PRE_DB"; put pre libreria db_root_password "$PRE_ROOT"
meta pre libreria .owner "999:10001"; meta pre libreria .mode 0440

for e in pro pre; do
  put "$e" finance db_password "$(val "$e" finance db_password 24)"; put "$e" finance db_root_password "$(val "$e" finance db_root_password 24)"
  put "$e" finance admin_password "$(val "$e" finance admin_password 24)"
  meta "$e" finance .owner "999:10001"; meta "$e" finance .mode 0440
  meta "$e" finance .owner.admin_password "10001:10001"; meta "$e" finance .mode.admin_password 0400
done

# platform: ficheros planos en /srv/secrets/platform (directorio especial "_" de secrets-sync) con distinto propietario (.owner.<clave>)
GRAFANA_PW="$(val platform _ grafana_admin_password 24)"
put platform _ grafana_admin_password "$GRAFANA_PW"
put platform _ alertmanager_webhook_secret "$WEBHOOK"
put platform _ restic_password "$(val platform _ restic_password 32)"
put platform _ cloudflare_api_token "sim-not-used-caddy-uses-tls-internal"
put platform _ cloudflared_tunnel_token "sim-not-used-no-tunnel"
meta platform _ .owner "0:0"; meta platform _ .mode 0400
meta platform _ .owner.grafana_admin_password "472:472"
meta platform _ .owner.alertmanager_webhook_secret "65534:65534"

"$HUB/platform/secrets/secrets-sync.sh" --src "$REPO"

umask 077
cat > "$CREDS" <<EOF
# Credenciales de PRUEBA del laboratorio WSL (generadas aleatoriamente; NO reutilizar). No versionar.
panel_admin_usuario=admin
panel_admin_password=$ADMIN_PW
grafana_usuario=admin
grafana_password=$GRAFANA_PW
alertmanager_webhook_bearer=$WEBHOOK
executor_token=$EXEC_TOKEN
mysql_pro_password=$PRO_DB
mysql_pro_root_password=$PRO_ROOT
mysql_pre_password=$PRE_DB
mysql_pre_root_password=$PRE_ROOT
EOF
echo "[make-secrets] credenciales en $CREDS (0600)"
