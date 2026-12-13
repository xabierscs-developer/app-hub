# Actualizacion de plataforma

Ventana: domingo de madrugada (el prune y Trivy corren de madrugada; evita solaparlos). Antes: `sudo systemctl start platform-backup.service` y confirma OK.

## 1. Sistema operativo
Los parches de seguridad son automaticos (`unattended-upgrades`; reinicio 04:30 solo si hace falta). Para una actualizacion manual:
```bash
sudo apt-get update && sudo apt-get full-upgrade
sudo needrestart -r l ; [ -f /var/run/reboot-required ] && sudo reboot
```
Tras reiniciar: `platform-up status`, PRE apagado, `tailscale status`, SSH por tailnet.

## 2. Docker / Compose / containerd (excluidos del auto-upgrade)
```bash
apt list --upgradable 2>/dev/null | grep -E 'docker|containerd'
sudo apt-get install --only-upgrade docker-ce docker-ce-cli containerd.io docker-compose-plugin docker-buildx-plugin
```
`live-restore` mantiene los contenedores durante el reinicio del demonio. Verifica `docker info | grep -i live` y alertas.
Cambios de `daemon.json`: edita `platform/host/docker/daemon.json`, `sudo bootstrap.sh ...` (idempotente) o copia y `systemctl restart docker`.

## 3. Plataforma (este repo)
```bash
cd /srv/platform && sudo -u <admin> git fetch && git log --oneline HEAD..origin/<rama>
sudo -u <admin> git pull --ff-only
sudo ./platform/host/bootstrap.sh --admin-user <usuario> --admin-key-file <pub>   # reinstala units y configs
```
Validar antes de aplicar:
```bash
docker compose -f platform/monitoring/compose.yaml --env-file /etc/platform/platform.env config -q
docker compose -f platform/edge/compose.yaml --env-file /etc/platform/platform.env config -q
docker run --rm -e TS_HOSTNAME=minipc.tail1234.ts.net -e TAILSCALE_IP=100.64.0.1 \
  -e ADMIN_UPSTREAM=a:1 -e ADMIN_API_UPSTREAM=a:2 -e LIBRERIA_PRO_UPSTREAM=b:1 -e LIBRERIA_PRE_UPSTREAM=c:1 \
  -e FINANCE_PRO_UPSTREAM=d:1 -e FINANCE_PRE_UPSTREAM=e:1 \
  -v "$PWD/platform/edge:/etc/caddy:ro" \
  app-hub/caddy:2 caddy validate --config /etc/caddy/Caddyfile
```
Aplicar: `sudo systemctl restart platform` (reinicia por servicio; PRO tiene un corte de segundos en el proxy) o por stack:
`docker compose -f platform/monitoring/compose.yaml --env-file /etc/platform/platform.env up -d`.
Caddy: `docker compose -f platform/edge/compose.yaml --env-file /etc/platform/platform.env build --pull && ... up -d`.

## 4. Imagenes
Las versiones estan fijadas en los compose: sube la etiqueta en un PR, revisa notas de version (Grafana/Prometheus/Loki rompen configuracion entre mayores), aplica con `up -d` y comprueba dashboards y `up == 1` en Prometheus.

## 5. Rollback
`git checkout <commit-anterior> -- platform/` + `up -d`. Los datos de Prometheus/Loki/Grafana estan en `/srv/data/platform`; ante un cambio de version mayor haz copia de ese directorio antes.

## 6. Cierre
Comprueba alertas activas, `docker ps --filter health=unhealthy`, `systemctl --failed`, y anota la actualizacion.

## 7. Migracion desde Cloudflare (servidor ya desplegado)
Ya no hay dominio propio ni exposicion publica: todo va por la tailnet con `TS_HOSTNAME` y un puerto por app.
1. En la consola de Tailscale activa MagicDNS y HTTPS Certificates; obten el nombre: `tailscale status --json | jq -r .Self.DNSName` (sin punto final).
2. `/etc/platform/platform.env`: borra `PUBLIC_DOMAIN`, `INTERNAL_DOMAIN` y `ACME_EMAIL`; anade `TS_HOSTNAME=<nombre>`; actualiza `GRAFANA_ROOT_URL=https://<TS_HOSTNAME>:3443`.
3. Apps ya desplegadas (`.env.pro` / `.env.pre`): `ADMIN_ORIGIN=https://<TS_HOSTNAME>`; `FINANCE_ORIGIN=https://<TS_HOSTNAME>:8443` (PRO) / `:8444` (PRE); `PAPELERIA_ALLOWED_HOSTS=<TS_HOSTNAME>:9443` (PRO) / `:9444` (PRE). Recrea esas apps.
4. Variables y secretos de CI: `ADMIN_API_URL` y `SMOKE_URL` (ver `docs/cicd.md`).
5. Para el contenedor viejo: `docker compose -f platform/edge/compose.yaml --profile tunnel down --remove-orphans` (con el compose anterior) y construye la imagen nueva (`build --pull`, `up -d`); se llama `app-hub/caddy:2` (borra `app-hub/caddy-cf:2`).
6. Borra los secretos `cloudflare_api_token` y `cloudflared_tunnel_token` del repo `app-hub-secrets` y de `/srv/secrets/platform`.
7. En Cloudflare: elimina el tunnel, los registros DNS `*.int.<dominio>` y `libreria.<dominio>`, y revoca el token de API. La libreria deja de ser publica.
8. Los navegadores deben abrir las URLs nuevas; finance PRE usa la cookie `finance_pre_session`.
