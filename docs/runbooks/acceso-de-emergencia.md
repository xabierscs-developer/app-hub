# Acceso de emergencia

Escenarios: Tailscale caido, SSH inaccesible, firewall mal configurado, olvido de claves.

## 1. Tailscale o internet caidos
1. Prueba desde otro nodo: `tailscale ping <host>`. Revisa estado del servicio en la consola web de Tailscale.
2. Si tienes acceso fisico: teclado + monitor (el mini PC no tiene GUI pero si consola TTY). Entra con el usuario admin (su clave SSH no sirve en consola: define antes una contrasena local fuerte con `sudo passwd <admin>`; sshd NO acepta contrasenas, la consola si).
3. `sudo systemctl status tailscaled; sudo tailscale up` ; `sudo journalctl -u tailscaled -e`.

## 2. SSH inaccesible o firewall bloquea todo
En consola:
```bash
sudo systemctl stop nftables            # abre la entrada temporalmente
sudo rm -f /etc/ssh/sshd_config.d/20-listen.conf && sudo sshd -t && sudo systemctl reload ssh   # vuelve a escuchar en todas las IP
```
Acceso por LAN temporal (alternativa): en `/etc/nftables.conf` descomenta la regla `ip saddr 192.168.1.0/24 tcp dport 22`, `sudo nft -c -f /etc/nftables.conf && sudo systemctl restart nftables`. **Revierte al terminar** y vuelve a ejecutar `platform-ssh-lockdown`.

## 3. Perdida de la clave SSH admin
En consola: anade una clave nueva a `/home/<admin>/.ssh/authorized_keys` (0600, propietario admin).

## 4. Plataforma colgada
```bash
sudo systemctl status platform; sudo platform-up status
docker ps -a --format 'table {{.Names}}\t{{.Status}}'
sudo systemctl restart platform
```
Detener PRE de golpe y liberar recursos: `docker ps -q --filter label=platform.env=pre | xargs -r docker stop`.
Sistema sin memoria: `systemd-cgls pre.slice`; para PRE por completo con `sudo systemctl kill pre.slice` (no afecta a PRO).

## 5. Panel de administracion caido
Todo se puede operar por SSH con `docker compose` (ver `platform-up`). El panel NO es punto unico de fallo.

## 6. Compromiso sospechado
Aisla el host: `sudo tailscale down` y trabaja desde la consola (no pares nftables: abriria la entrada). Conserva logs (`journalctl --since -2d > /srv/backups/incidente.log`) y sigue `rotacion-de-secretos.md`.

## Que tener preparado (fuera del servidor)
Contrasena de consola del admin, clave age y `restic_password` en gestor offline, acceso a la consola Tailscale, Cloudflare y GitHub (con 2FA y codigos de recuperacion).
