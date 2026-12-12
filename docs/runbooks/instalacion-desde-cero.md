# Instalacion desde cero

Objetivo: de un Debian 12/13 recien instalado (netinst, sin GUI) a plataforma + PRO funcionando.
Requisitos: acceso por consola/teclado la primera vez, cuenta Tailscale, dominio en Cloudflare, repo de secretos con clave age.

## 1. Preparacion del disco y SO
1. Instala Debian con solo "utilidades estandar del sistema" y "servidor SSH". Disco NVMe para `/` y `/srv/data`; segundo disco montado en `/srv/backups` (fstab por UUID, `noatime`).
2. Comprueba: `lsblk -f && findmnt /srv/backups` (debe ser un disco distinto del de datos).
3. Opcional BIOS: "Restore on AC power loss = Power On".

## 2. Clonar y bootstrap
```bash
sudo apt-get update && sudo apt-get install -y git
sudo git clone https://github.com/<org>/app-hub.git /srv/platform
cd /srv/platform
sudo ./platform/host/bootstrap.sh --admin-user <usuario> --admin-key-file /ruta/clave.pub \
     [--with-nut] [--with-fail2ban|--with-crowdsec]
```
Comprueba: `docker compose version && tailscale version && systemctl is-active nftables chrony unattended-upgrades`
(`nftables` aun sin cargar: es intencionado).

## 3. Tailscale (antes de cerrar nada)
```bash
sudo tailscale up --ssh=false --hostname=minipc --advertise-tags=tag:server
tailscale ip -4            # anota la IP -> TAILSCALE_IP
```
Autoriza el nodo en la consola de Tailscale, desactiva key expiry para el tag del servidor y limita ACLs (`tag:ci` solo a 443).

## 4. Cerrar SSH y firewall (SIN perder acceso)
1. Desde OTRO equipo: `ssh <usuario>@<ip-tailscale>` debe funcionar.
2. En el servidor: `sudo platform-ssh-lockdown` y abre una **segunda** sesion por la IP Tailscale para comprobar.
3. `sudo systemctl restart nftables && sudo nft list table inet host_fw`.
4. Comprueba desde la LAN (no tailnet): `nc -zv <ip-lan> 22` debe fallar; `ssh` por tailscale sigue OK.
5. Si algo falla: consola fisica y `sudo systemctl stop nftables`.

## 5. Configuracion y secretos
```bash
sudoedit /etc/platform/platform.env      # dominios, TAILSCALE_IP, PRO_APPS
# (bootstrap.sh ya ejecuto platform/host/prepare-dirs.sh: /srv/data/<env>/libreria/{mysql,backups} y /srv/data/platform/*)
sudo cp /srv/platform/platform/backup/restic.env.example /etc/platform/restic.env && sudo chmod 0600 /etc/platform/restic.env
sudo age-keygen -o /root/.config/sops/age/keys.txt       # o restaura la clave existente (ver recuperacion)
sudo ./platform/secrets/secrets-sync.sh --src /root/app-hub-secrets
sudo ls -l /srv/secrets/platform /srv/secrets/pro/*      # 0400, propietarios correctos
```
Genera lo que falte: `./platform/secrets/gen-secret.sh --out /srv/secrets/platform/restic_password` (guarda copia OFFLINE).

## 6. Arrancar
```bash
sudo systemctl start platform
sudo platform-up status
curl -fsS http://127.0.0.1:9090/-/ready ; curl -fsS http://127.0.0.1:3000/api/health
```
Tunnel opcional: `docker compose -f platform/edge/compose.yaml --env-file /etc/platform/platform.env --profile tunnel up -d`.
Crea en Cloudflare los registros DNS internos `*.int.<dominio>` -> IP Tailscale (solo DNS, sin proxy) y la ruta del tunnel `libreria.<dominio>` -> `http://caddy:80`.

## 7. Verificacion final
- `https://admin.int.<dominio>` y `https://grafana.int.<dominio>` abren desde la tailnet y NO desde Internet.
- `https://libreria.<dominio>` responde via Cloudflare; la IP publica del router no tiene puertos abiertos (`nmap` externo).
- `sudo systemctl start platform-backup.service` termina OK y `/srv/data/platform/textfile/backup.prom` existe; en Prometheus `backup_last_success_timestamp`.
- `sudo systemctl start platform-restore-test.service` termina OK.
- `sudo reboot`: tras arrancar, PRO y plataforma estan arriba y PRE apagado.
- `systemctl list-timers | grep -E 'backup|trivy|prune'`.
