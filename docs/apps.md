# Añadir una aplicación nueva (10 minutos)

Para API y SPA usa la [skill de alta](../.agents/skills/alta-app/SKILL.md). El [servicio del host](runbooks/sincronizacion-catalogo.md) sincroniza el catálogo validado y solicita su recarga al executor.

Requisitos: imagen Docker propia que escuche en un puerto no privilegiado, con healthcheck HTTP y sin necesidad de root.

## 1. Catálogo: `apps/<id>/app.yaml`
Copia `docs/templates/app.yaml`. Formato exacto (lo parsea el executor):

```yaml
id: libreria
name: Librería Punto Aparte
repo: xabierscs-developer/libreria-punto-aparte
dependsOn: []            # ids de otras apps
environments:
  pro:
    project: libreria-pro        # proyecto Compose
    dir: .                       # relativo a apps/<carpeta>/
    files: [compose.yaml]
    envFile: .env.pro            # el executor escribe aquí las variables de imagen
    autostart: true
    selfManaged: false           # solo true para la propia plataforma
    capabilities: [pause]
    images:                      # una entrada por componente desplegable
      - repo: ghcr.io/xabierscs-developer/libreria-punto-aparte
        variable: LIBRERIA_API_IMAGE
    health: { services: [app, spa], timeoutSeconds: 180 }
  pre: { … igual con project libreria-pre, files [compose.yaml, compose.pre.yaml], envFile .env.pre, autostart: false }
```
El esquema es `apps/app.schema.json` (`make validate-catalog`). El deployment id de la API es `<id>:<env>`. La carpeta puede llamarse distinto al `id` (`apps/libreria-punto-aparte/` → `libreria`).

**Convención de ids (decidida):** el `id` de catálogo es corto (`libreria`) y es el que usan la API (`libreria:pro`), la etiqueta `platform.app`, los directorios `/srv/data/<env>/libreria` y `/srv/secrets/<env>/libreria` y los ficheros `app-<id>.yml` de Prometheus. El nombre del repo, de la carpeta y de las imágenes (`libreria-punto-aparte`, `spa-libreriapuntoaparte`) no cambia. `apps/libreria-punto-aparte/openapi.yaml` es la API propia de la app (no usa ids de plataforma; no se toca) y los ejemplos de `platform/openapi.yaml` ya usan `libreria`.

## 2. Compose: `apps/<carpeta>/compose.yaml` (+ `compose.pre.yaml`, `compose.build.yaml`)
Copia `docs/templates/compose.yaml` y respeta el patrón:
- Sin `build:`; `image: ${<APP>_IMAGE:?…}` por digest. `compose.build.yaml` opcional para desarrollo.
- `name: <id>-${ENV}`, redes `<id>-${ENV}-front` y, si hay BD, `<id>-${ENV}-back` con `internal: true`. Solo el servicio de entrada publica `127.0.0.1:${APP_PORT}` y/o se une a la red externa `edge`.
- Datos en `/srv/data/${ENV}/<id>/…`; secretos como Docker secrets desde `/srv/secrets/${ENV}/<id>/*` (la app lee `*_FILE`).
- Endurecimiento: `user` no root, `read_only` + `tmpfs`, `cap_drop: [ALL]`, `no-new-privileges`, `mem_limit`, `cpus`, `pids_limit`, logging `json-file` con rotación, `healthcheck`.
- Labels `platform.app`, `platform.env`, `platform.component`; `platform.backup=mysql|postgres` en la BD para que el backup la descubra.
- `restart: unless-stopped` en PRO; `compose.pre.yaml`: `restart: 'no'`, límites menores y otro `APP_PORT`.
- Ejemplos de `.env.pro.example` / `.env.pre.example` (sin secretos) junto al compose; el catálogo exige que existan.

Valida: `ENV=pro <APP>_IMAGE=x/y@sha256:<64 ceros> docker compose -f compose.yaml config --quiet`. Los entornos declarados se validan automáticamente con `python3 scripts/validate-compose.py` en CI y en `make validate-compose`.

## 3. Repo de la aplicación
1. Registra el nombre y el ID numérico del repo en `ids` de `.github/workflows/resolve-source.yaml` en app-hub. Obtén el ID con `gh api repos/<owner>/<repo> --jq .id`. Integra ese cambio en app-hub antes de fijar su SHA en el repo nuevo.
2. Copia `docs/templates/ci-cd.yaml` a `.github/workflows/ci-cd.yaml`. Sustituye `<app-hub-sha>` en todas sus apariciones por el SHA revisado que incluye el registro. Ajusta `<repo>`, `<app-id>`, `test` y `codeql-language`.
3. Copia `dependabot.yml` y `CODEOWNERS` a `.github/`.
4. Configura ramas, entornos, secretos y variables según [Configuración de PRE por rama](manual-pre.md#configuración-manual-obligatoria-en-github).
5. Crea los directorios/secretos en el servidor (`/srv/data/<env>/<id>`, `/srv/secrets/<env>/<id>`), con los propietarios que pida el compose (p. ej. MySQL `999:999`).
6. Añade el sitio en `platform/edge/sites/` (Caddy) apuntando a `<proyecto>-<servicio>-1:<puerto>` en la red `edge`. Cada app tiene su propio puerto: declara `{$TS_HOSTNAME}:<puerto>` con `bind {$TAILSCALE_IP}` e `import tls_tailnet`, y publica ese puerto en `platform/edge/compose.yaml` (`${TAILSCALE_IP}:<puerto>:<puerto>`). Puertos usados: 443, 3443, 8443, 8444, 9443, 9444.
7. Crea los tokens CI (`release:pre`, `release:pro`) para el nuevo `deploymentIds`.

## 4. Primer despliegue
Una vez instalado el workflow en `develop`, protege esa rama y la rama de prueba. En Actions, ejecuta `ci-cd` desde `develop` con `source-ref=feature/<rama>`. Verifica en el panel y con `SMOKE_URL` que PRE está sirviendo el SHA esperado. Un push a `develop` conserva el despliegue automático de PRE. Un merge a `main` vuelve a probar PRE antes de pedir la aprobación de `production`.

## Varios componentes (SPA + API)
Declara una entrada `images[]` por repo/variable. Cada repo usa `app: <id>` y envía solo su imagen; el executor cambia únicamente su variable. Ejemplos: `libreria` y `finance` (api + spa; `finance` es solo tailnet, ver `apps/finance/README.md`).

## Plataforma propia
Si la app es la propia plataforma de administración, marca `selfManaged: true` (ver `docs/cicd.md`). El `exec-appadministration` tiene plantilla de workflow en `docs/templates/ci-cd-exec-appadministration.yaml` hasta que exista el repo.
