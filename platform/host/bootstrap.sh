#!/usr/bin/env bash
# Bootstrap idempotente del host Debian 12/13 (sin GUI). Ejecutar como root.
# Uso: sudo ./bootstrap.sh --admin-user NOMBRE --admin-key-file ~/.ssh/id_ed25519.pub [opciones]
set -euo pipefail

HOST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HOST_DIR/../.." && pwd)"

ADMIN_USER=""
ADMIN_KEY_FILE=""
WITH_DEPLOY_USER=0
WITH_NUT=0
WITH_FAIL2BAN=0
WITH_CROWDSEC=0
ENABLE_FIREWALL=0
SRV=/srv
DAEMON_JSON=""

usage() {
  cat <<EOF
Uso: $0 --admin-user USER --admin-key-file FILE.pub [opciones]
  --with-deploy-user   crea el usuario 'deploy' sin shell (reservado, no se usa por defecto)
  --with-nut           instala NUT (SAI/UPS)
  --with-fail2ban      instala fail2ban
  --with-crowdsec      instala CrowdSec desde su repo oficial
  --enable-firewall    activa nftables (HACERLO SOLO con Tailscale ya conectado)
  --srv DIR            raiz de datos (por defecto /srv)
  --daemon-json FILE   daemon.json alterno (simulacion WSL: wsl-sim/docker/daemon.json); por defecto docker/daemon.json
EOF
}

log() { printf '\033[1;34m[bootstrap]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[bootstrap] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --admin-user) ADMIN_USER="${2:?}"; shift 2 ;;
    --admin-key-file) ADMIN_KEY_FILE="${2:?}"; shift 2 ;;
    --with-deploy-user) WITH_DEPLOY_USER=1; shift ;;
    --with-nut) WITH_NUT=1; shift ;;
    --with-fail2ban) WITH_FAIL2BAN=1; shift ;;
    --with-crowdsec) WITH_CROWDSEC=1; shift ;;
    --enable-firewall) ENABLE_FIREWALL=1; shift ;;
    --srv) SRV="${2:?}"; shift 2 ;;
    --daemon-json) DAEMON_JSON="${2:?}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage; die "opcion desconocida: $1" ;;
  esac
done

[[ $EUID -eq 0 ]] || die "ejecuta como root"
[[ -n "$ADMIN_USER" ]] || { usage; die "falta --admin-user"; }
[[ -n "$ADMIN_KEY_FILE" && -r "$ADMIN_KEY_FILE" ]] || die "falta --admin-key-file legible (evita quedarte sin acceso SSH)"
[[ "$ADMIN_USER" != "root" ]] || die "el usuario admin no puede ser root"

# shellcheck disable=SC1091
. /etc/os-release
[[ "${ID:-}" == "debian" ]] || die "solo Debian (detectado: ${ID:-?})"
CODENAME="${VERSION_CODENAME:?no se pudo detectar VERSION_CODENAME}"
case "$CODENAME" in bookworm|trixie) ;; *) die "Debian 12/13 soportado; detectado $CODENAME" ;; esac
ARCH="$(dpkg --print-architecture)"
export DEBIAN_FRONTEND=noninteractive

install_file() { # origen destino modo
  install -D -m "$3" "$1" "$2"
}

# --------------------------------------------------------------------- paquetes
log "Paquetes base"
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
  ca-certificates curl gnupg sudo git jq rsync unzip vim-tiny less htop iotop-c \
  nftables unattended-upgrades apt-listchanges needrestart chrony \
  smartmontools lm-sensors restic gzip zstd openssh-server logrotate cron \
  apt-transport-https age

if ! command -v sops >/dev/null 2>&1; then
  log "sops no disponible en apt: descarga el .deb de https://github.com/getsops/sops/releases y verifica su checksum (ver platform/secrets/README.md)"
fi

# --------------------------------------------------------------------- usuarios
log "Usuario admin: $ADMIN_USER"
if ! id "$ADMIN_USER" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "$ADMIN_USER"
fi
usermod -aG sudo "$ADMIN_USER"
install -d -m 0700 -o "$ADMIN_USER" -g "$ADMIN_USER" "/home/$ADMIN_USER/.ssh"
touch "/home/$ADMIN_USER/.ssh/authorized_keys"
chmod 0600 "/home/$ADMIN_USER/.ssh/authorized_keys"
chown "$ADMIN_USER:$ADMIN_USER" "/home/$ADMIN_USER/.ssh/authorized_keys"
while IFS= read -r key; do
  [[ -z "$key" || "$key" == \#* ]] && continue
  grep -qxF "$key" "/home/$ADMIN_USER/.ssh/authorized_keys" || echo "$key" >> "/home/$ADMIN_USER/.ssh/authorized_keys"
done < "$ADMIN_KEY_FILE"

if [[ $WITH_DEPLOY_USER -eq 1 ]]; then
  log "Usuario deploy (sin shell, sin docker, sin sudo)"
  id deploy >/dev/null 2>&1 || useradd --system --create-home --shell /usr/sbin/nologin deploy
fi

# ------------------------------------------------------------------ estructura /srv
log "Estructura $SRV"
install -d -m 0755 "$SRV"
install -d -m 0755 -o "$ADMIN_USER" -g "$ADMIN_USER" "$SRV/platform"
install -d -m 0750 "$SRV/data"
for d in pro pre platform; do install -d -m 0750 "$SRV/data/$d"; done
install -d -m 0700 "$SRV/secrets"
for d in pro pre platform; do install -d -m 0700 "$SRV/secrets/$d"; done
install -d -m 0700 "$SRV/backups"
# node_exporter (nobody) lee las metricas de backup/restore-test: el directorio debe ser atravesable (0755; los .prom son 0644)
install -d -m 0755 "$SRV/data/platform/textfile"
install -d -m 0750 /etc/platform
# prometheus (nobody:65534), grafana (472), loki (10001) escriben en sus datos
install -d -m 0750 -o 65534 -g 65534 "$SRV/data/platform/prometheus"
install -d -m 0750 -o 472 -g 472 "$SRV/data/platform/grafana"
install -d -m 0750 -o 10001 -g 10001 "$SRV/data/platform/loki"
install -d -m 0750 -o 65534 -g 65534 "$SRV/data/platform/alertmanager"
log "Directorios de datos con propietarios (prepare-dirs.sh)"
"$HOST_DIR/prepare-dirs.sh" --srv "$SRV"
if [[ ! -f /etc/platform/platform.env ]]; then
  install -m 0640 "$HOST_DIR/platform.env.example" /etc/platform/platform.env
  log "Creado /etc/platform/platform.env: EDITALO (dominio, IP Tailscale, etc.)"
fi

# -------------------------------------------------------------------- Docker
if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  log "Docker Engine + compose plugin (repo oficial)"
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $CODENAME stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -qq
  apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
DAEMON_JSON="${DAEMON_JSON:-$HOST_DIR/docker/daemon.json}"
[[ -r "$DAEMON_JSON" ]] || die "daemon.json no legible: $DAEMON_JSON"
install -d -m 0755 /etc/docker
if ! cmp -s "$DAEMON_JSON" /etc/docker/daemon.json; then
  log "Instalando daemon.json ($DAEMON_JSON)"
  install -m 0644 "$DAEMON_JSON" /etc/docker/daemon.json
  systemctl restart docker
fi
systemctl enable --now docker

# ------------------------------------------------------------------- Tailscale
if ! command -v tailscale >/dev/null 2>&1; then
  log "Tailscale (repo oficial)"
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/$CODENAME.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/$CODENAME.tailscale-keyring.list" -o /etc/apt/sources.list.d/tailscale.list
  apt-get update -qq
  apt-get install -y -qq tailscale
fi
systemctl enable --now tailscaled

# ------------------------------------------------------------------- opcionales
if [[ $WITH_NUT -eq 1 ]]; then
  log "NUT"
  apt-get install -y -qq nut
  log "Configura /etc/nut/{ups.conf,upsmon.conf,nut.conf}; ver docs/runbooks/instalacion-desde-cero.md"
fi
if [[ $WITH_FAIL2BAN -eq 1 ]]; then
  log "fail2ban"
  apt-get install -y -qq fail2ban
  systemctl enable --now fail2ban
fi
if [[ $WITH_CROWDSEC -eq 1 ]] && ! command -v cscli >/dev/null 2>&1; then
  log "CrowdSec (repo oficial; revisa el script descargado antes de confiar)"
  tmp="$(mktemp)"
  curl -fsSL https://install.crowdsec.net -o "$tmp"
  bash "$tmp"
  rm -f "$tmp"
  apt-get install -y -qq crowdsec crowdsec-firewall-bouncer-nftables
fi

# ----------------------------------------------------------- configuracion host
log "sysctl, limits, journald, apt"
install_file "$HOST_DIR/sysctl.d/90-platform.conf" /etc/sysctl.d/90-platform.conf 0644
sysctl --system >/dev/null
install_file "$HOST_DIR/limits.d/90-platform.conf" /etc/security/limits.d/90-platform.conf 0644
install_file "$HOST_DIR/journald.conf.d/50-platform.conf" /etc/systemd/journald.conf.d/50-platform.conf 0644
systemctl restart systemd-journald
install_file "$HOST_DIR/apt/50unattended-upgrades" /etc/apt/apt.conf.d/50unattended-upgrades 0644
install_file "$HOST_DIR/apt/20auto-upgrades" /etc/apt/apt.conf.d/20auto-upgrades 0644
systemctl enable --now chrony smartmontools unattended-upgrades 2>/dev/null || true

log "sshd (sin ListenAddress hasta que Tailscale este activo; ver ssh-lockdown.sh)"
install_file "$HOST_DIR/sshd_config.d/10-hardening.conf" /etc/ssh/sshd_config.d/10-hardening.conf 0644
sed -i "s/__ADMIN_USER__/$ADMIN_USER/g" /etc/ssh/sshd_config.d/10-hardening.conf
sshd -t
systemctl reload ssh

install_file "$HOST_DIR/ssh-lockdown.sh" /usr/local/sbin/platform-ssh-lockdown 0755
install_file "$HOST_DIR/trivy-scan.sh" /usr/local/sbin/platform-trivy-scan 0755
install_file "$HOST_DIR/platform-up.sh" /usr/local/sbin/platform-up 0755

log "nftables"
install_file "$HOST_DIR/nftables.conf" /etc/nftables.conf 0644
nft -c -f /etc/nftables.conf
if [[ $ENABLE_FIREWALL -eq 1 ]]; then
  ip link show tailscale0 >/dev/null 2>&1 || die "tailscale0 no existe: ejecuta 'tailscale up' antes de --enable-firewall"
  systemctl enable --now nftables
  log "Firewall activo (entrada solo por tailscale0 y loopback)"
else
  systemctl enable nftables
  log "Firewall instalado pero NO cargado ahora. Tras 'tailscale up' y validar acceso: systemctl restart nftables"
fi

# -------------------------------------------------------------------- systemd
log "Unidades systemd"
for u in "$HOST_DIR"/systemd/* "$REPO_ROOT"/platform/backup/systemd/*; do
  install_file "$u" "/etc/systemd/system/$(basename "$u")" 0644
done
systemctl daemon-reload
systemctl enable platform.service
systemctl enable --now docker-prune.timer trivy-scan.timer platform-backup.timer platform-restore-test.timer

cat <<EOF

Bootstrap completado. Siguientes pasos manuales:
  1. tailscale up --ssh=false --hostname=<nombre> --advertise-tags=tag:server   (autoriza en la consola)
  2. Prueba SSH por la IP Tailscale desde otro equipo y despues: platform-ssh-lockdown
  3. systemctl restart nftables   (o relanza con --enable-firewall)
  4. Edita /etc/platform/platform.env, clona app-hub en $SRV/platform, crea secretos (platform/secrets)
  5. docker network create edge; docker network create plat (platform-up lo hace) y: systemctl start platform
EOF
