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
docker run --rm -e ACME_EMAIL=a@b.c -e PUBLIC_DOMAIN=x.com -e INTERNAL_DOMAIN=i.x.com -e TAILSCALE_IP=100.64.0.1 \
  -e ADMIN_UPSTREAM=a:1 -e LIBRERIA_PRO_UPSTREAM=b:1 -e LIBRERIA_PRE_UPSTREAM=c:1 \
  -v "$PWD/platform/edge:/etc/caddy:ro" -v /srv/secrets/platform/cloudflare_api_token:/run/secrets/cloudflare_api_token:ro \
  app-hub/caddy-cf:2 caddy validate --config /etc/caddy/Caddyfile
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
