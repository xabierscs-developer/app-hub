# appadministration: panel de administración (spa + mic + executor)

Tres servicios en un único Compose (`compose.yaml`, proyecto `appadministration`, solo PRO, `selfManaged`):

| Servicio | Imagen (GHCR, por digest) | Usuario | Red | Función |
|---|---|---|---|---|
| `spa` | `spa-appadministration` (`ADMIN_SPA_IMAGE`) | 101 | `edge`, `plat` | nginx: panel React; proxea `/api/` a `mic` (REST + SSE). Publica `127.0.0.1:8090` -> 8080 (diagnóstico) |
| `mic` | `mic-appadministration` (`ADMIN_MIC_IMAGE`) | 10001 | `plat` | API Spring Boot (8090) y actuator en **8092** (`readiness`, `prometheus`). **Sin Docker** |
| `executor` | `exec-appadministration` (`ADMIN_EXECUTOR_IMAGE`) | 10002 + grupo `docker` | `plat` | Único con `docker.sock` (equivale a root). Sin puertos publicados; API en 8091 solo para `mic` |

```text
Caddy (tailnet) ──> spa:8080 ──/api/──> mic:8090 ──Bearer──> executor:8091 ──> docker.sock
        └────── /api/* directo a mic:8090 (SSE sin buffering) ──┘          Prometheus ──> mic:8092
```

`mic` no monta `docker.sock`: toda operación sobre contenedores pasa por el executor con un token Bearer. `mic` y
`executor` ven el clon de `app-hub` en la **misma ruta absoluta** que el host (`APPHUB_HOST_PATH`, solo lectura),
para que `docker compose` resuelva las rutas de los despliegues en el host.

## Secretos

Ficheros en `/srv/secrets/pro/appadministration/` (se sincronizan con `platform/secrets/secrets-sync.sh`):

| Fichero | Lo usa | Contenido |
|---|---|---|
| `admin_password` | mic (`ADMIN_PASSWORD`, configtree) | contraseña del administrador inicial `admin` (≥ 12 caracteres) |
| `executor_token` | mic y executor (`EXECUTOR_TOKEN_FILE`) | token Bearer compartido mic -> executor |
| `admin_secret_key` | mic (`ADMIN_SECRET_KEY_FILE`) | clave AES-GCM de los secretos de canales (≥ 16 bytes) |
| `webhook_secret` | mic (`ALERTMANAGER_WEBHOOK_SECRET`) | secreto del webhook de Alertmanager (Bearer o HMAC) |
| `ghcr_readonly` | executor (`EXECUTOR_REGISTRY_CREDENTIALS_FILE`) | `usuario:token` de GitHub con permiso solo `read:packages`, para `docker pull` de imágenes privadas de GHCR |

Propietario y modo: mic es `10001` y el executor `10002` (grupo `10002`), así que el repo de secretos lleva
`pro/appadministration/.owner` = `10001:10002` y `.mode` = `0440`. Para Alertmanager copia el **mismo valor** de
`webhook_secret` a `/srv/secrets/platform/alertmanager_webhook_secret` (`65534:65534`, `0400`).
Genera valores con `platform/secrets/gen-secret.sh` (`-n 32`, `--hex`), sin salto de línea final.

## Preparación en Debian

Desde un host con `bootstrap.sh` ya ejecutado (instala Docker y crea los directorios):

```sh
# Clon de app-hub en la ruta que usará APPHUB_HOST_PATH
sudo git clone https://github.com/<org>/app-hub.git /srv/platform

# Directorios de datos y propietarios (idempotente; bootstrap.sh ya lo llama)
sudo /srv/platform/platform/host/prepare-dirs.sh
#   /srv/data/platform/appadministration  10001:10001   (mic: usuarios, auditoría, historial)
#   /srv/data/platform/executor           10002:10002   (executor: estado)
#   /srv/data/platform/prometheus-targets root 0755

# Secretos (ver arriba) y redes externas (platform-up las crea también)
sudo ./platform/secrets/secrets-sync.sh --src /root/app-hub-secrets --env pro --app appadministration
docker network create edge; docker network create plat      # si no existen

# Configuración (sin secretos)
cd /srv/platform/apps/appadministration
sudo cp .env.pro.example .env.pro
getent group docker | cut -d: -f3          # -> DOCKER_GID
sudoedit .env.pro                          # APPHUB_HOST_PATH, ADMIN_ORIGIN (HTTPS exacto del panel), DOCKER_GID, imágenes
```

Variables de imagen: `ADMIN_MIC_IMAGE`, `ADMIN_SPA_IMAGE`, `ADMIN_EXECUTOR_IMAGE` (`repo@sha256:...`). El primer
arranque se hace a mano; después las escribe el release controlado (`docs/cicd.md`).

## Arranque

```sh
cd /srv/platform/apps/appadministration
docker compose --env-file .env.pro config --quiet
docker compose --env-file .env.pro pull
docker compose --env-file .env.pro up -d --wait
docker compose --env-file .env.pro ps
```

En producción lo levanta `platform-up` (`PRO_APPS="appadministration:appadministration ..."` en
`/etc/platform/platform.env`); Caddy lo publica solo en la tailnet (`platform/edge/sites/admin.caddy`).
Prometheus: copia `prometheus-target.example.yml` a `/srv/data/platform/prometheus-targets/app-appadministration.yml`
(mic, actuator `appadministration-mic-1:8092`).

Healthchecks: `mic` consulta `readiness` en 8092 (con `bash`, la imagen no trae `curl`), `executor` `GET /healthz`,
`spa` `GET /healthz`. `mic` espera al `executor` sano; `spa` espera a `mic`.

## Prueba

1. Local en el host: `curl -fsS http://127.0.0.1:8090/healthz` (spa) y `docker compose ... ps` con los tres `healthy`.
2. Desde la tailnet: abre `https://admin.<INTERNAL_DOMAIN>`; inicia sesión como `admin` con `admin_password`.
   `POST /session` acepta también `username` para usuarios creados en el panel.
3. Comprueba que ves `libreria` (PRE y PRO) y que `GET /api/administration/v1/events` mantiene el stream abierto.
4. Humo con contenedores temporales (no toca producción): construye las tres imágenes y ejecuta
   `python3 smoke_test.py` desde esta carpeta (catálogo temporal con Nginx y MySQL 8.4).

## Mantenimiento

```sh
docker compose --env-file .env.pro logs --tail=100 -f mic
docker compose --env-file .env.pro up -d --wait     # tras cambiar imágenes/variables
```

La plataforma es `selfManaged`: la API normal no permite `stop/restart/pause` sobre ella; solo un release
controlado (`POST /deployments/appadministration:pro/releases`). Emergencia: `docker compose` directo en el host o
`DEPLOY_MODE=ssh scripts/deploy.sh ...` (ver `docs/cicd.md`). El historial y las claves de idempotencia viven en
`/srv/data/platform/appadministration` (incluido en el backup).

`compose.build.yaml` es solo para desarrollo local (construye desde los repos hermanos).
