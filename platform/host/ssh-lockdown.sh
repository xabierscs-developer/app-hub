#!/usr/bin/env bash
# Limita sshd a la IP de Tailscale. Ejecutar como root cuando 'tailscale ip -4' devuelva IP
# y hayas comprobado que entras por ella desde otro equipo.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "ejecuta como root" >&2; exit 1; }
ts_ip="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
[[ -n "$ts_ip" ]] || { echo "Tailscale sin IP: ejecuta 'tailscale up' primero" >&2; exit 1; }

conf=/etc/ssh/sshd_config.d/20-listen.conf
printf '# Generado por platform-ssh-lockdown\nListenAddress %s\n' "$ts_ip" > "$conf"
if ! sshd -t; then
  rm -f "$conf"
  echo "sshd -t fallo; revertido" >&2
  exit 1
fi
# net.ipv4.ip_nonlocal_bind=1 (sysctl) permite arrancar sshd antes de que tailscale0 tenga IP
systemctl reload ssh
echo "sshd escucha solo en $ts_ip. Mantén tu sesion abierta y prueba una nueva antes de salir."
