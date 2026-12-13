# platform/

Infraestructura del host Debian y de la plataforma (ver `docs/ARQUITECTURA.md`). Todo se instala desde
este repo clonado en `/srv/platform` (la ruta es el supuesto base; `PLATFORM_ROOT` en `platform.env`).

| Carpeta | Contenido |
|---|---|
| `host/` | `bootstrap.sh`, `prepare-dirs.sh` (datos y propietarios), sshd, nftables, apt, sysctl/limits/journald, `daemon.json`, units systemd (`pre.slice`, `platform.service`, prune, Trivy), `platform-up.sh` |
| `edge/` | Caddy (xcaddy: ratelimit; certificados de tailscaled); `sites/*.caddy`, un puerto por app |
| `monitoring/` | Prometheus, node_exporter, cAdvisor, smartctl (profile `smart`), blackbox, Alertmanager, Loki, Alloy, Grafana, ntfy (profile `ntfy`) |
| `backup/` | `backup.sh`, `restore.sh`, `restore-test.sh`, `restic.env.example`, timers |
| `secrets/` | SOPS + age: `.sops.yaml`, `secrets-sync.sh`, `gen-secret.sh` |
| `registry/` | Zot opcional (se usa GHCR por defecto) |
| `openapi.yaml` | Contrato 1.3.0 de la API de administracion (mic lo implementa; ver `docs/ARQUITECTURA.md`, Estado de implementacion) |

Runbooks en `docs/runbooks/`.

## Supuestos

- Debian 12 o 13, sin GUI, un host, Docker Engine 29 + Compose v2 desde el repo oficial.
- Tailscale ya es la via de administracion; sshd y Caddy (443, 3443, 8443, 8444, 9443, 9444) solo escuchan en la IP de Tailscale.
- No hay exposicion publica: todo el acceso es por la tailnet, con UN nombre MagicDNS (`TS_HOSTNAME`) y UN puerto por app. Los certificados los emite tailscaled (requiere MagicDNS y HTTPS Certificates activos) y Caddy los obtiene por el socket `/var/run/tailscale/tailscaled.sock` montado en el contenedor.
- Redes externas `edge` y `plat` (las crea `platform-up`). Las apps deben unirse a `edge` para que Caddy y
  Prometheus las alcancen por nombre de contenedor (`edge/app-edge.override.example.yaml`).
- Nombres de contenedor (proyecto Compose `<proyecto>-<servicio>-1`): panel `appadministration-spa-1:8080` (SPA) y
  `appadministration-mic-1:8090` (API); libreria el servicio **spa**: `libreria-pro-spa-1:8080`, `libreria-pre-spa-1:8080`; finance servicio **spa**: `finance-pro-spa-1:8080`, `finance-pre-spa-1:8080` (`FINANCE_*_UPSTREAM`).
  Si cambian, ajusta `ADMIN_UPSTREAM`, `ADMIN_API_UPSTREAM`, `LIBRERIA_*_UPSTREAM` en `/etc/platform/platform.env`.
- El repo de secretos es aparte y privado; nada secreto se versiona aqui.

## Convenciones que cumplen las apps (`apps/**`, verificadas con `docker compose config`)

- Etiquetas en cada contenedor: `platform.app=<id>`, `platform.env=pro|pre`, `platform.component`; en la BD ademas
  `platform.backup=mysql|postgres` (libreria: servicio `mysql`). `backup.sh` descubre las BD por esa etiqueta.
- Credenciales de BD por secreto: `backup.sh` lee `MYSQL_ROOT_PASSWORD_FILE` (`/run/secrets/db_root_password`, legible por
  el usuario del contenedor) o `MYSQL_ROOT_PASSWORD`; Postgres: `POSTGRES_PASSWORD_FILE`/`POSTGRES_PASSWORD` y `POSTGRES_USER`.
- PRE: `cgroup_parent: pre.slice` en cada servicio de `compose.pre.yaml` (tope CPU/RAM definido en `host/systemd/pre.slice`).
- Red `edge` externa en los servicios que Caddy o Prometheus alcanzan (spa de libreria, spa de appadministration, `app` de
  libreria para el scrape). Puertos publicados solo en `127.0.0.1`. Ver advertencia en `host/nftables.conf`.
- Metricas: libreria `libreria-<env>-app-1:8080/actuator/prometheus`; mic en el puerto de gestion **8092**
  (`appadministration-mic-1:8092`); finance en su puerto de gestion **8081** (`finance-<env>-app-1:8081`). Plantillas `prometheus-targets.example/` -> `/srv/data/platform/prometheus-targets/app-<id>.yml`
  (y `apps/<app>/prometheus-target.example.yml`). PRE no se declara (apagado = `AppTargetDown`).
- Datos y propietarios: `host/prepare-dirs.sh` (lo llama `bootstrap.sh`).

## Variables (`/etc/platform/platform.env`, ver `host/platform.env.example`)

`PLATFORM_ROOT`, `TS_HOSTNAME`, `TAILSCALE_IP`, `PRO_APPS`
(`dir:proyecto ...`), `ADMIN_UPSTREAM`, `LIBRERIA_PRO_UPSTREAM`, `LIBRERIA_PRE_UPSTREAM`, `SECRETS_DIR`,
`DATA_DIR`, `GRAFANA_ROOT_URL`. Backup: `/etc/platform/restic.env` (`backup/restic.env.example`).

## Secretos de plataforma (`/srv/secrets/platform/`, 0400)

| Fichero | Propietario | Usado por |
|---|---|---|
| `grafana_admin_password` | 472:472 | Grafana |
| `alertmanager_webhook_secret` | 65534:65534 (0400) | Alertmanager -> `Authorization: Bearer` hacia mic; mismo valor que `webhook_secret` de appadministration |
| `restic_password` | root | backup |

Usa `.owner` en el repo de secretos (`secrets/README.md`) para fijar el propietario.

## Alertas

Alertmanager envia el webhook v4 a `http://mic:8090/api/administration/v1/alerts/webhook/alertmanager` con
`Authorization: Bearer` (`credentials_file` = `alertmanager_webhook_secret`), autenticacion admitida desde el contrato 1.3.0
(Alertmanager no puede firmar HMAC). mic reenvia a los canales del panel (ntfy, telegram, email, webhook).

ntfy: el perfil `ntfy` levanta el servidor. Por la via de mic basta crear un canal `ntfy` en el panel. Directo desde
Alertmanager, ntfy (>= 2.14, el compose usa 2.14.0; recomendable subir) incluye la plantilla predefinida `alertmanager`
(<https://docs.ntfy.sh/publish/#pre-defined-templates>): receptor webhook a `http://ntfy:80/<topic>?template=alertmanager`
con token Bearer. Esta comentado en `monitoring/alertmanager/alertmanager.yml` con los pasos (token, secreto, ruta
`continue: true`). No hace falta un puente externo.

## Comandos utiles

```bash
sudo ./platform/host/bootstrap.sh --admin-user admin --admin-key-file ~/clave.pub
sudo systemctl start platform            # monitoring + PRO + edge
docker compose -f platform/edge/compose.yaml --env-file /etc/platform/platform.env --profile tunnel up -d
docker compose -f platform/monitoring/compose.yaml --env-file /etc/platform/platform.env --profile smart up -d
sudo systemctl start platform-backup.service; journalctl -u platform-backup -e
```

Nota: `platform.service` no levanta los perfiles opcionales (`tunnel`, `smart`, `ntfy`): arrancalos a mano
o define `COMPOSE_PROFILES` en `/etc/platform/platform.env`.

## Validacion en CI/local

```bash
docker run --rm -v "$PWD/platform:/mnt:ro" koalaman/shellcheck:stable -x /mnt/host/*.sh /mnt/backup/*.sh /mnt/secrets/*.sh
docker run --rm --entrypoint promtool -v "$PWD/platform/monitoring/prometheus:/p:ro" prom/prometheus:v3.5.0 check rules /p/rules/alerts.yml
docker build -t app-hub/caddy:2 platform/edge   # y caddy validate (ver runbook de actualizacion)
```
