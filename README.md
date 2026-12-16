# app-hub

Repositorio central de la plataforma privada sobre un host Debian: contratos API, catálogo y Compose de las
aplicaciones, infraestructura del host (Caddy, monitorización, backups, secretos) y scripts de despliegue.
El servidor se reconstruye desde este repo + backup de datos + repo de secretos.

Para agentes de IA, consulta la [skill de alta de aplicaciones](.agents/skills/alta-app/SKILL.md) para crear el catálogo, Compose y los consumidores OpenAPI.
Para actualizar el catálogo tras la validación de GitHub Actions, instala el [temporizador de sincronización](docs/runbooks/sincronizacion-catalogo.md).


## Repos y su rol

| Repo | Rol |
|---|---|
| `app-hub` (este) | Contrato `platform/openapi.yaml` (v1.3.0), catálogo `apps/*/app.yaml`, Compose, `platform/` (host, edge, monitoring, backup, secrets), workflows reutilizables de CI/CD, `scripts/` |
| `mic-appadministration` | API de administración (Java 21 / Spring Boot). Sin acceso a Docker; habla con el executor |
| `spa-appadministration` | Panel React servido por nginx; consume la API |
| `exec-appadministration` | Executor (Go): único servicio con `docker.sock`; operaciones cerradas sobre el catálogo |
| `libreria-punto-aparte` | API de la librería (Java 21 + MySQL 8.4); id de catálogo `libreria` |
| `spa-libreriapuntoaparte` | Frontend de la librería (nginx) |
| `mic-finance` | API de finanzas personales (Java 21 + MySQL 8.4); id de catalogo `finance`, solo tailnet. [`apps/finance/README.md`](apps/finance/README.md) |
| `spa-finance` | Frontend de finance (nginx) |
| `app-hub-secrets` (privado) | Secretos cifrados con SOPS + age; nada secreto vive aquí |

## Arquitectura

```mermaid
flowchart LR
  GH[GitHub Actions + GHCR] -- tailnet, token CI --> CADDY
  ADM[Administrador] -- Tailscale --> CADDY
  subgraph Debian
    CADDY[Caddy] --> SPA[spa admin] --> MIC[mic API] --> EXE[executor] --> DK[(Docker)]
    CADDY --> MIC
    CADDY --> LSPA[libreria spa] --> LAPP[libreria app] --> DB[(MySQL)]
    CADDY --> FSPA[finance spa] --> FAPP[finance app] --> FDB[(MySQL)]
    PROM[Prometheus + Alertmanager] -. scrape .-> MIC & LAPP
    PROM -- webhook bearer --> MIC
    BKP[restic backup] -. volcados .-> DB
  end
```

PRO arranca con el sistema; PRE (`libreria-pre`) solo bajo demanda y acotado por `pre.slice`. `mic` **no** monta
`docker.sock`: solo el `executor` lo hace. No hay exposicion publica: todo (panel, Grafana, finance, libreria) se ve solo desde la tailnet, con un nombre MagicDNS y un puerto por app (443 panel, 3443 Grafana, 8443/8444 finance PRO/PRE, 9443/9444 libreria PRO/PRE). Guia completa: [`docs/guia-despliegue.md`](docs/guia-despliegue.md).

## Documentación

- [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md): decisiones, redes, seguridad y **estado de implementación** (qué está verificado y qué no).
- [`docs/cicd.md`](docs/cicd.md): pipeline por digest, contrato del token CI, rollback.
- [`docs/manual-pre.md`](docs/manual-pre.md): probar ramas en PRE sin merge, configuración segura de GitHub, despliegue independiente y restauración.
- [`docs/apps.md`](docs/apps.md): añadir una aplicación nueva (catálogo, Compose, edge, tokens).
- [`platform/README.md`](platform/README.md): host, edge, monitorización, backup, secretos, alertas.
- [`apps/appadministration/README.md`](apps/appadministration/README.md): panel (spa + mic + executor).
- [`apps/finance/README.md`](apps/finance/README.md): finanzas personales (spa + API + MySQL, solo tailnet).
- Runbooks en [`docs/runbooks/`](docs/runbooks/): [instalación desde cero](docs/runbooks/instalacion-desde-cero.md),
  [actualización](docs/runbooks/actualizacion-de-plataforma.md), [rotación de secretos](docs/runbooks/rotacion-de-secretos.md),
  [recuperación ante desastres](docs/runbooks/recuperacion-ante-desastres.md), [acceso de emergencia](docs/runbooks/acceso-de-emergencia.md),
  [checklist de seguridad](docs/runbooks/checklist-seguridad.md), [restauración de finance](docs/runbooks/restauracion-finance.md).

## Quickstart: de un Debian limpio al panel (10 pasos)

Detalle y comprobaciones en [`instalacion-desde-cero.md`](docs/runbooks/instalacion-desde-cero.md).

1. Instala Debian 12/13 sin GUI (SSH); segundo disco en `/srv/backups`.
2. `sudo git clone https://github.com/<org>/app-hub.git /srv/platform` y `cd /srv/platform`.
3. `sudo ./platform/host/bootstrap.sh --admin-user <usuario> --admin-key-file <clave.pub>` (Docker, Tailscale, directorios con propietarios vía `prepare-dirs.sh`).
4. `sudo tailscale up --ssh=false --hostname=minipc --advertise-tags=tag:server`; anota `tailscale ip -4`.
5. Prueba SSH por la IP Tailscale desde otro equipo, luego `sudo platform-ssh-lockdown` y `sudo systemctl restart nftables`.
6. Activa MagicDNS y HTTPS Certificates en la consola de Tailscale y edita `/etc/platform/platform.env` (`TS_HOSTNAME`, `TAILSCALE_IP`, `PRO_APPS`, upstreams) y copia `restic.env.example` a `/etc/platform/restic.env`.
7. Secretos: `sudo ./platform/secrets/secrets-sync.sh --src /root/app-hub-secrets` (incluye `alertmanager_webhook_secret` = `webhook_secret`).
8. Configura las apps: `apps/appadministration/.env.pro` y `apps/libreria-punto-aparte/.env.pro` desde sus `.env.*.example` (imágenes por digest, `DOCKER_GID`, `ADMIN_ORIGIN`).
9. `sudo systemctl start platform` (redes `edge`/`plat`, monitorización, apps PRO, Caddy); copia las plantillas `platform/monitoring/prometheus-targets.example/*.yml` a `/srv/data/platform/prometheus-targets/`.
10. Abre `https://<TS_HOSTNAME>` desde la tailnet e inicia sesión como `admin` con `admin_password`.

## Laboratorio en WSL2 (servidor simulado)

[platform/host/wsl-sim/](platform/host/wsl-sim/README.md) convierte una distro WSL2 Debian en el servidor (bootstrap, monitorizacion,
Caddy con TLS interno, apps PRO, PRE bajo demanda, backups, secretos SOPS) y usa Windows como cliente (ssh lab-server,
https://lab.localtest.me:7443). Incluye el procedimiento exacto, las diferencias con un servidor real y como destruirlo.

## Validación local

`make validate` (Docker): OpenAPI, `docker compose config`, catálogo, shellcheck, actionlint, yamllint.
