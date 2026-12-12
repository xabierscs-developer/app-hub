#!/usr/bin/env bash
# Simulacion WSL2: ajustes del host DESPUES de bootstrap.sh (idempotente, como root). Ver README.md de esta carpeta.
#   1. firewall nftables: NO se carga (en WSL "mirrored" el trafico de localhost entra por loopback0 y la politica DROP
#      cortaria hasta SSH/Caddy local; y no hay tailscale0). La sintaxis ya la valida bootstrap.sh con `nft -c`.
#   2. tailscaled: no se usa (necesita login interactivo); la tailnet se simula con localhost.
#   3. sshd: puerto 2222 solo en loopback (sshd_config.d/20-wsl-sim.conf).
#   4. /etc/platform/platform.env y restic.env de la simulacion; estructura de datos de Caddy/registro.
#   5. unidades platform-op@ del executor (/run/platform-ops) para operaciones de host.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HUB="${PLATFORM_ROOT:-/srv/platform}"
SIMDIR="$HUB/platform/host/wsl-sim"
SRC=/srv/src

systemctl disable --now nftables 2>/dev/null || true
nft delete table inet host_fw 2>/dev/null || true
systemctl disable --now tailscaled 2>/dev/null || true

install -m 0644 "$SIMDIR/sshd_config.d/20-wsl-sim.conf" /etc/ssh/sshd_config.d/20-wsl-sim.conf
sshd -t && systemctl reload ssh

install -d -m 0750 /etc/platform
if ! cmp -s "$SIMDIR/platform.env.sim" /etc/platform/platform.env; then
  [[ -e /etc/platform/platform.env && ! -e /etc/platform/platform.env.orig ]] && cp /etc/platform/platform.env /etc/platform/platform.env.orig
  install -m 0640 "$SIMDIR/platform.env.sim" /etc/platform/platform.env
fi
[[ -e /etc/platform/restic.env ]] || install -m 0600 "$HUB/platform/backup/restic.env.example" /etc/platform/restic.env

install -d -m 0750 /srv/data/platform/caddy/data /srv/data/platform/caddy/config /srv/data/platform/registry-sim
install -d -m 0755 /srv/platform-sim-state

# Operaciones de host del executor (reboot/shutdown/backup/restore-test/refresh-images/prune)
if [[ -d "$SRC/exec-appadministration/deploy/systemd" ]]; then
  (cd "$SRC/exec-appadministration/deploy/systemd" && sh ./install.sh)
fi
# Secretos: gen-secret para restic si faltase lo gestiona make-secrets.sh
echo "[apply-host-sim] OK"
