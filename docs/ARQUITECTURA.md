# Plataforma privada sobre Debian: arquitectura

Punto de partida real: `app-hub` (contratos y Compose), `mic-appadministration` (Java 21 / Spring Boot), `spa-appadministration` (React), `libreria-punto-aparte` (backend + SPA + MySQL 8.4), `mic-finance` + `spa-finance` (finanzas personales, solo tailnet), Tailscale Serve para el acceso. El diseño evoluciona eso; no lo reemplaza.

## 0. Principios

1. **Un host, Docker Compose, sin orquestador.** Kubernetes no resuelve ningún problema que tengas hoy.
2. **Todo es código** en `app-hub` (GitOps simple): el servidor se reconstruye desde Git + backup de datos + secretos.
3. **Privado por defecto.** Sin exposicion publica: todo es accesible solo desde la tailnet.
4. **Cada componente se añade cuando duele no tenerlo** (sección 13).
5. **Contratos estables** (variables de entorno, S3, SQL, AMQP/NATS, OIDC, OpenTelemetry) para poder migrar a K3s/AWS sin reescribir aplicaciones.

## 1. Vista general

```mermaid
flowchart TB
  subgraph Internet
    GH[GitHub + Actions + GHCR]
    ADM[Tu portatil / movil]
  end
  TS[Tailscale]
  ADM --> TS
  GH -- runner sale hacia fuera --> RUN

  subgraph Debian[Mini PC Debian - nftables, SSH solo por clave y solo Tailscale]
    CADDY[Caddy reverse proxy]
    TS --> CADDY

    subgraph net_edge[red edge]
      CADDY
    end

    subgraph PLAT[Plataforma - siempre activa]
      PANEL[SPA admin]
      API[mic-appadministration API]
      EXE[executor - privilegiado, aislado]
      OBS[Prometheus, Loki, Grafana, Alertmanager]
      AUTH[OIDC: Zitadel / Keycloak]
      REG[Registro: Zot]
      BKP[restic]
    end

    subgraph PRO[PRO - siempre activo]
      PA[apps]
      PDB[(DB)]
      PMQ[NATS / RabbitMQ]
      PS3[(Garage S3)]
    end

    subgraph PRE[PRE - bajo demanda]
      QA[apps]
      QDB[(DB)]
    end

    RUN[Runner CI - aislado]
    CADDY --> PANEL & PA & QA
    PANEL --> API --> EXE
    EXE -- docker.sock proxy filtrado --> DOCKER[(Docker Engine)]
    API --> AUTH
    OBS -. scrape .-> PA & QA & DOCKER
    BKP -. cifrado .-> OFF[(Disco externo + nube barata)]
  end
```

## 2. Decisiones por componente (con alternativas)

### 2.1 Base del sistema

| Tema | Elección | Por qué | Alternativas |
|---|---|---|---|
| SO | Debian 12/13 netinst, sin GUI | Estable, poco RAM | Ubuntu Server (más cambios/snaps) |
| Runtime | Docker Engine + Compose v2 (modo **rootless no**, sí userns-remap opcional) | Simple, ya lo usas | Podman (más seguro, peor ecosistema Compose), K3s (prematuro) |
| Firewall | `nftables` (o `ufw` encima) política DROP entrante | Estándar | firewalld |
| SSH | Solo claves, `PermitRootLogin no`, escucha solo en IP Tailscale | Reduce superficie a 0 | Puerto expuesto + fail2ban |
| Parches | `unattended-upgrades` (security) + reinicio programado | Gratis | Ansible periódico |
| Disco | ext4 o btrfs; SSD NVMe + 2.º disco USB/SATA para backups | Backups fuera del disco de datos | ZFS (mucha RAM, innecesario) |

> **Aviso Docker + nftables:** Docker inserta sus propias reglas y salta el firewall del host para puertos publicados. Regla de oro: **publicar puertos solo en `127.0.0.1`** (como ya haces) y dejar que Caddy/Tailscale sean la única entrada. Reglas propias en la cadena `DOCKER-USER`.

### 2.2 Acceso remoto y exposición

| Necesidad | Elección | Por qué |
|---|---|---|
| Admin privado | **Tailscale** (ya lo usas) + ACLs/tags | Cero puertos abiertos, SSO, MagicDNS. Headscale si quieres 100% self-hosted más adelante |
| Exposicion | **Ninguna**: sin exposicion publica | Todo (panel, Grafana, apps PRO y PRE) es solo tailnet; sin tunnel, DNS externo ni dominio propio |
| Reverse proxy | **Caddy** | HTTPS automático, config mínima, ~20 MB RAM |
| DNS y certificados | **MagicDNS** + HTTPS Certificates de Tailscale (`tailscale cert`) | Un unico nombre `<host>.<tailnet>.ts.net`; los certificados los emite tailscaled y Caddy los obtiene por su socket (`get_certificate tailscale`) |

Alternativas proxy: Traefik (autodescubrimiento por labels de Docker; útil si el panel crea apps dinámicamente, pero necesita acceso al socket → mayor riesgo; Caddy + ficheros generados por tu executor es más seguro), Nginx (más manual), NPM (GUI, poco auditable).

Nombres y puertos: un solo nombre MagicDNS (`TS_HOSTNAME`) y UN PUERTO POR APP, publicados solo en la IP de Tailscale: 443 panel, 3443 Grafana, 8443/8444 finance PRO/PRE, 9443/9444 libreria PRO/PRE. Ya no hay exposicion publica (se eliminaron el tunel y el DNS externos).

### 2.3 Equivalencias AWS

| AWS | Elegir | Cuándo | Notas / descartados |
|---|---|---|---|
| EC2 / ECS | Docker Compose + tu panel | Ya | K3s cuando haya 2+ nodos y necesites reprogramar cargas |
| S3 | **Garage** (ligero, Rust, ~50 MB) o **SeaweedFS** | Cuando una app guarde ficheros | **MinIO**: la edición comunitaria ha recortado funciones/consola y su mantenimiento es incierto; no es ya la opción por defecto. Mientras tanto basta un volumen |
| RDS | **PostgreSQL 16/17** (nuevo) + **MySQL 8.4** (ya lo usas) en contenedor, 1 instancia por entorno, 1 BD/usuario por app | Ya | Backups con `pg_dump`/`mysqldump` + WAL opcional. No una DB por app si son pequeñas |
| SQS/SNS | **NATS JetStream** (≈20 MB) o **RabbitMQ** (≈150 MB) | Primera app con eventos | NATS: colas+pub/sub+streams, muy ligero. RabbitMQ si quieres AMQP clásico. **Kafka: no** |
| Lambda | **Jobs efímeros** (`docker run --rm`) lanzados por el panel + `ofelia`/cron del propio host; para webhooks, un endpoint en tu API | Cuando haya tareas | OpenFaaS/Knative: sobredimensionado. n8n para workflows (opcional) |
| API Gateway | **Caddy** (rutas, rate-limit con `caddy-ratelimit`, TLS, auth con OIDC/forward-auth) | Ya | Kong/APISIX/Traefik solo con muchas APIs |
| CloudWatch | **Prometheus + Grafana + Loki + Alertmanager**, cAdvisor, node_exporter, Alloy | Fase 2 | Alternativa ligera: VictoriaMetrics en lugar de Prometheus; Beszel/Netdata para empezar |
| Secrets Manager | **SOPS + age** (secretos cifrados en Git) → ficheros en `/srv/secrets` montados como Docker secrets | Ya | **OpenBao/Vault** cuando necesites rotación dinámica y auditoría fina. Infisical como alternativa con UI |
| IAM | **Zitadel** o **Keycloak** (OIDC); roles en tu API | Cuando haya >1 usuario real o apps SaaS | Authelia (más ligero, solo forward-auth). Al principio: tu propio login + Tailscale ya es válido |
| ECR | **Zot** (ligero, OCI) o **GHCR** | Ya: GHCR; registro local si quieres evitar descarga/subida | Docker `registry:2` (sin UI), Harbor (pesado, 2-3 GB RAM: no) |
| Route 53 | MagicDNS de Tailscale | Ya | Ver arriba |

### 2.4 Lo que NO instalar todavía
Kubernetes/K3s, Harbor, Kafka, Vault en HA, Ceph/Longhorn, ELK, Istio/service mesh, LocalStack en producción. LocalStack solo en tests de CI si alguna app usa SDK de AWS real.

## 3. Redes, volúmenes y directorios

### 3.1 Redes Docker

```mermaid
flowchart LR
  edge[edge: Caddy]
  plat[plat: panel, API, executor, observabilidad]
  pro_front[pro_front] --- pro_back[pro_back internal]
  pre_front[pre_front] --- pre_back[pre_back internal]
  edge --> pro_front & pre_front & plat
```

- `edge`: solo Caddy. Es la única red que ve el proxy.
- `<app>_<env>_front`: contenedores que reciben tráfico del proxy (los web/API). Caddy se conecta aquí.
- `<env>_back` con `internal: true`: BD, colas, S3. **Sin salida a Internet ni al host.**
- `plat`: plataforma. Prometheus se conecta (como cliente) a las redes de métricas.
- PRE y PRO **nunca comparten red**. Un contenedor PRE no puede resolver ni alcanzar la BD PRO.

### 3.2 Directorios (host)

```
/srv/
├── platform/                 # repo app-hub (git clone, solo lectura salvo deploy)
│   ├── apps/<app>/{compose.yaml,compose.pre.yaml,env.*.example}
│   ├── platform/{caddy,monitoring,registry,executor}/
│   └── docs/
├── data/                     # SOLO datos persistentes (lo que se respalda)
│   ├── pro/<app>/{db,s3,uploads}/
│   ├── pre/<app>/...
│   └── platform/{grafana,prometheus,loki,zitadel,executor}/
├── secrets/                  # 0700 root; descifrados por SOPS en arranque
│   ├── pro/<app>/*.secret
│   └── pre/<app>/*.secret
├── backups/                  # 2º disco montado aparte
└── runners/                  # workspace del runner (partición/ruta aparte)
```

Reglas: volúmenes nombrados o bind a `/srv/data/<env>/<app>`; nunca datos dentro del repo; nombre de proyecto Compose `<app>-<env>` (ya lo haces: `libreria-pre`, `libreria-pro`).

### 3.3 Configuración y secretos

- `env/*.env` no secretas versionadas; secretos en `*.sops.yaml` (age) en un repo **privado** `app-hub-secrets`.
- La clave age privada vive en el servidor (`/root/.config/sops/age/keys.txt`) y en un gestor de contraseñas fuera de línea.
- Compose usa `secrets:` con `file:`; la app lee `*_FILE` (Spring: `spring.config.import=configtree:/run/secrets/`).
- Contraseñas **distintas** por entorno; PRE nunca recibe datos reales sin anonimizar.

## 4. Aislamiento PRE / PRO

| Capa | PRO | PRE |
|---|---|---|
| Compose project | `app-pro` | `app-pre` |
| Redes | `pro_*` | `pre_*` |
| Datos | `/srv/data/pro` | `/srv/data/pre` |
| Secretos | `/srv/secrets/pro` | `/srv/secrets/pre` |
| URL (tailnet) | `https://<TS_HOSTNAME>:<puerto PRO>` | `https://<TS_HOSTNAME>:<puerto PRE>` |
| Recursos | `restart: unless-stopped`, límites holgados, prioridad alta | `restart: "no"`, `mem_limit`/`cpus` bajos, `cpu_shares` menor, **cgroup slice** con tope global (p.ej. 30 % CPU / 4 GB) |
| Arranque | Con el sistema | Solo bajo demanda; no arranca tras reinicio |
| Credenciales externas (APIs de pago, SMTP) | Reales | Sandbox/falsas |

Refuerzos: `cap_drop: [ALL]`, `no-new-privileges`, `read_only: true` donde se pueda, usuario no root, `pids_limit`. Aislamiento del tope global de PRE con un slice systemd (`docker` `cgroup-parent=pre.slice`).

## 5. Plataforma de administración

### 5.1 Principio de seguridad clave

Un servicio con `/var/run/docker.sock` equivale a root en el host si se compromete. **Implementado:** `mic-appadministration` ya NO monta el socket; solo el `executor` lo hace (apps/appadministration/compose.yaml). Esquema:

```mermaid
flowchart LR
  SPA[SPA React] -- HTTPS+OIDC/Sesion+CSRF --> API[API Spring Boot<br/>hexagonal, SIN docker]
  API -- gRPC/HTTP local + mTLS/token firmado --> EXE[Executor<br/>servicio minimo]
  EXE -- allowlist de operaciones --> DK[docker.sock]
  EXE --> SYS[systemd / host ops]
  API --> DB[(Postgres plataforma)]
  API --> AUD[(auditoria append-only)]
  EXE -. eventos .-> API
  API -- SSE/WebSocket --> SPA
```

- **API (internet-facing a nivel tailnet)**: autenticación, autorización, dominio, auditoría, catálogo. **No tiene acceso a Docker.**
- **Executor** (servicio pequeño, pocas dependencias; puede ser Go/Rust o un módulo Java mínimo): único con acceso a Docker, expone **operaciones cerradas** (`start/stop/restart/pause/unpause/deploy(app,env,imageDigest)/rollback/logs/stats/exec-job`), nunca "ejecuta este comando". Valida app/env contra el catálogo, no acepta rutas ni argumentos libres, firma/verifica las peticiones y registra todo.
- Un paso previo y barato: **`tecnativa/docker-socket-proxy`** entre API y Docker con solo `CONTAINERS`, `POST` limitado, `EXEC=0`, `IMAGES` etc. Ya reduce mucho el riesgo mientras escribes el executor.
- Operaciones del host (reiniciar, apagar, temperatura): solo vía executor, con lista blanca (`systemctl reboot`) y confirmación reforzada (reautenticación).

### 5.2 Backend hexagonal (Java 21, Spring Boot 3)

```
mic-appadministration/
├── domain/            # Application, Environment, Deployment, Release, Operation, Alert, Dependency
├── application/       # casos de uso (puertos de entrada): StartApp, Deploy, Rollback, ToggleEnv...
│   └── port/{in,out}  # puertos
├── adapters/in/       # REST (generado desde openapi.yaml), SSE/WebSocket, webhook GitHub (HMAC)
├── adapters/out/      # ExecutorClient, MetricsPrometheus, LogsLoki, Persistence (JPA/Postgres), Notifier
└── bootstrap/         # configuración Spring
```

Ya sigues este patrón por capas y contrato OpenAPI. Añadir: ArchUnit para imponer que `domain` no depende de Spring.

Módulos nuevos mínimos: `catalog` (apps, envs, dependencias, versiones), `deployments` (historial, rollback por digest), `operations` (idempotencia, ya existe), `monitoring` (consultas a Prometheus/Loki), `alerts` (webhook de Alertmanager → notificaciones), `audit`.

Tiempo real: **SSE** para logs y estado (más simple que WebSocket, atraviesa proxies); WebSocket solo si hace falta bidireccional.

Persistencia: pasar de fichero JSON a **PostgreSQL** (o SQLite+WAL si quieres consumo mínimo) cuando incorpores historial y auditoría.

Autorización: roles `viewer`, `operator`, `deployer`, `admin`; permisos por entorno (un `operator` puede tocar PRE, solo `admin` PRO). Auditoría: quién, qué, cuándo, IP, resultado, `requestId`, inmutable (tabla append-only + export a Loki).

### 5.3 Dependencias entre apps
Campo `dependsOn` en el catálogo (`app-b:pro` requiere `shared-postgres:pro`). Al arrancar PRE, el planificador hace orden topológico y arranca solo lo necesario; al parar avisa de dependientes.

### 5.4 Interruptor de PRE
`POST /environments/pre/activate|deactivate`: arranca el proxy PRE y los servicios marcados, aplica TTL opcional (auto-apagado tras N horas sin tráfico: alerta + stop). Mientras está apagado, PRE consume 0 RAM.

## 6. CI/CD

```mermaid
flowchart LR
  A[push / PR] --> B[Tests + lint]
  B --> C[SAST CodeQL / Semgrep<br/>SCA Dependabot, secretos gitleaks]
  C --> D[Build imagen<br/>buildx, SBOM, Trivy]
  D --> E[Push GHCR :sha + digest]
  E --> F[Deploy PRE<br/>via API/executor]
  F --> G[Smoke tests / e2e Playwright]
  G --> H{Aprobacion manual<br/>GitHub Environment 'production'}
  H --> I[Deploy PRO por digest]
  I --> J[Healthcheck + ventana de observacion]
  J -- falla --> K[Rollback automatico al digest anterior]
```

### 6.1 Cómo llega el despliegue al servidor (de más a menos recomendado)

1. **Pull-based, sin runner en el servidor (recomendado al inicio):** el workflow, tras publicar la imagen, llama a tu API por Tailscale (acción `tailscale/github-action` con OAuth/tag efímero) o la API recibe un **webhook firmado** y despliega **por digest**. GitHub no tiene credenciales SSH del servidor.
2. **Runner self-hosted solo para PRE** y para tareas pesadas, en un entorno aislado (ver 6.3).
3. SSH desde Actions al servidor: evitar.

Despliegue siempre por **digest inmutable** (`ghcr.io/org/app@sha256:...`), no por `latest`. Rollback = redesplegar el digest anterior (guardado en el historial). Migraciones de BD (Flyway) deben ser compatibles hacia atrás (expand/contract) para que el rollback sea posible.

### 6.2 Workflow de ejemplo (microservicio Java)

```yaml
name: ci-cd
on:
  push: { branches: [develop, main] }
  pull_request:
permissions: { contents: read }

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21, cache: maven }
      - run: mvn -B verify
      - uses: gitleaks/gitleaks-action@v2

  codeql:
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    permissions: { security-events: write, contents: read }
    steps:
      - uses: actions/checkout@v4
      - uses: github/codeql-action/init@v3
        with: { languages: java-kotlin }
      - uses: github/codeql-action/autobuild@v3
      - uses: github/codeql-action/analyze@v3

  image:
    needs: [test]
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    permissions: { contents: read, packages: write, id-token: write }
    outputs: { digest: ${{ steps.build.outputs.digest }} }
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
      - uses: docker/login-action@v3
        with: { registry: ghcr.io, username: ${{ github.actor }}, password: ${{ secrets.GITHUB_TOKEN }} }
      - id: build
        uses: docker/build-push-action@v6
        with:
          push: true
          tags: ghcr.io/${{ github.repository }}:${{ github.sha }}
          provenance: true
          sbom: true
      - uses: aquasecurity/trivy-action@0.28.0
        with:
          image-ref: ghcr.io/${{ github.repository }}@${{ steps.build.outputs.digest }}
          severity: CRITICAL,HIGH
          exit-code: 1

  deploy-pre:
    needs: image
    runs-on: ubuntu-latest
    environment: pre
    steps:
      - uses: tailscale/github-action@v3
        with:
          oauth-client-id: ${{ secrets.TS_OAUTH_ID }}
          oauth-secret: ${{ secrets.TS_OAUTH_SECRET }}
          tags: tag:ci
      - run: |
          curl -fsS -X POST https://<TS_HOSTNAME>/api/administration/v1/deployments/app-pre/release \
            -H "Authorization: Bearer ${{ secrets.DEPLOY_TOKEN_PRE }}" \
            -H "Idempotency-Key: ${{ github.sha }}" \
            -H 'Content-Type: application/json' \
            -d '{"image":"ghcr.io/${{ github.repository }}@${{ needs.image.outputs.digest }}"}'
      - run: npx playwright test   # smoke contra URL PRE

  deploy-pro:
    needs: [image, deploy-pre]
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: production      # exige aprobación manual
    steps:
      - uses: tailscale/github-action@v3
        with:
          oauth-client-id: ${{ secrets.TS_OAUTH_ID }}
          oauth-secret: ${{ secrets.TS_OAUTH_SECRET }}
          tags: tag:ci
      - run: ./scripts/deploy.sh pro "${{ needs.image.outputs.digest }}"   # despliega, espera health, rollback si falla
```

Ajustes: `deploy-pro` usa un token **distinto** y con permiso solo de `release` en PRO; el ACL de Tailscale limita `tag:ci` a los puertos 443, 8443, 8444, 9443 y 9444.

### 6.3 Self-hosted runner: cómo hacerlo sin comprometer PRO

Riesgo: un PR malicioso o una dependencia comprometida ejecuta código en tu máquina.

- Solo en repos **privados** y nunca en PRs de forks.
- Runner **efímero** (`--ephemeral`) en contenedor/VM propia (por ejemplo, contenedor rootless con Docker-in-Docker sysbox, o idealmente VM ligera), **sin** acceso al socket de Docker del host, sin montar `/srv`, en red sin ruta a `pro_*`/`plat`, límites de CPU/RAM.
- Sin secretos de PRO en ese runner.
- Para empezar: **usa runners alojados por GitHub** (2000 min/mes gratis en privados, ilimitado en públicos). El runner propio solo cuando haya cuello de botella (builds largos, ARM) o necesites acceso a algo local.

## 7. Comunicación entre servicios

| Tipo | Mecanismo |
|---|---|
| Navegador → app | HTTPS → Caddy → contenedor (`front`) |
| App → App (síncrono) | HTTP/REST interno por nombre DNS Docker dentro del mismo entorno; opcional JWT servicio-a-servicio |
| App → eventos | NATS JetStream / RabbitMQ (`<env>_back`); eventos con esquema versionado (CloudEvents + JSON Schema/AsyncAPI) |
| App → BD | Usuario por app con privilegios mínimos; esquema propio |
| App → objetos | API S3 (Garage) con claves por app/bucket |
| Webhooks entrantes | Solo desde la tailnet (sin exposicion publica) -> Caddy -> endpoint con firma HMAC y rate-limit |
| Jobs / batch | Contenedor efímero lanzado por executor o scheduler; resultado en Loki |
| Observabilidad | `/actuator/prometheus` (métricas) + logs JSON a stdout (Loki vía Alloy) + OTLP (trazas, opcional) |

Convención de los contratos de infraestructura de cada app (12-factor): config por entorno, `/actuator/health/liveness|readiness`, logs a stdout, `SIGTERM` limpio, sin estado local salvo volumen declarado. Con esto una app puede pasar a K3s o ECS sin tocarse.

## 8. Seguridad (checklist)

- [ ] SSH: solo clave, solo vía Tailscale, `AllowUsers`, 2FA opcional (`pam_google_authenticator`).
- [ ] `nftables` DROP entrante; ningún puerto abierto en el router.
- [ ] `unattended-upgrades` + reinicio nocturno con `needrestart`.
- [ ] **CrowdSec** (opcional) o fail2ban si expones algo directo.
- [ ] Contenedores: usuario no root, `cap_drop ALL`, `no-new-privileges`, FS de solo lectura, límites.
- [ ] Imágenes: base mínima (distroless/temurin-jre-alpine), Trivy en CI y semanal sobre lo desplegado; Dependabot; fijar por digest.
- [ ] Docker socket: nunca montado en apps; proxy filtrado o executor.
- [ ] Secretos: SOPS+age; nada en variables de entorno visibles con `docker inspect` si es posible (usar archivos).
- [ ] Sin exposicion publica: Caddy `rate_limit`, cabeceras de seguridad, CORS estricto.
- [ ] Panel y BD **nunca** publicados; solo en Tailscale.
- [ ] Auditoría: log append-only de operaciones del panel + `auditd` para `docker`/`ssh`/`sudo`.
- [ ] Backups cifrados (restic), prueba de restauración trimestral.
- [ ] Tailscale: ACL por tags, aprobación de dispositivos, key expiry activado en dispositivos de usuario (en el servidor puede desactivarse con tag).
- [ ] 2FA en GitHub y Tailscale; claves de acceso (passkeys).

## 9. Consumo estimado (1 host, 16 GB RAM recomendado; 8 GB posible sin PRE simultáneo)

| Componente | RAM | CPU en reposo | Disco |
|---|---|---|---|
| Debian + Docker | 0.5 GB | <2 % | 6 GB |
| Caddy | 80 MB | ~0 | — |
| Tailscale | 40 MB | ~0 | — |
| Prometheus (15 d) + node_exporter + cAdvisor | 400-600 MB | 2-4 % | 2-5 GB |
| Loki + Alloy (14 d) | 300-500 MB | 2-3 % | 5-10 GB |
| Grafana | 150-250 MB | ~0 | 0.5 GB |
| Alertmanager | 30 MB | ~0 | — |
| API admin (Spring Boot) | 300-400 MB (`-Xmx256m`) | ~0 | — |
| SPA admin (nginx estático) | 10 MB | ~0 | — |
| Executor | 20-50 MB | ~0 | — |
| Zitadel/Keycloak (opcional) | 400-800 MB | ~0 | 1 GB |
| Zot (opcional) | 50 MB | ~0 | según imágenes |
| **Plataforma total** | **≈ 1.8-2.5 GB** | | **≈ 15-25 GB** |
| PRO por app Spring + MySQL/Postgres | 350 MB + 400 MB | | datos |
| NATS | 20 MB | | |
| Garage | 50 MB | | datos |
| **PRE** activo (app + BD) | 0.7-1 GB por app | | datos |

Variantes ligeras: sustituir Prometheus+Loki+Grafana por **Beszel** o **Netdata** al principio (<150 MB); usar PostgreSQL/MySQL **compartido por entorno** con varias BDs; `-XX:+UseSerialGC -Xmx` en las JVM pequeñas.

Mínimo recomendado: **16 GB RAM, NVMe 500 GB-1 TB, segundo disco para backups, SAI/UPS**. Consumo eléctrico típico de un mini PC (N100/Ryzen bajo consumo): 6-15 W en reposo.

Métricas físicas: `node_exporter` (CPU, RAM, disco, red, uptime, `hwmon` temperaturas); SMART con `smartctl_exporter`; consumo eléctrico real solo con enchufe inteligente (Shelly/Tasmota) o RAPL en Intel (`node_exporter` `--collector.rapl`, parcial y solo CPU).

## 10. Riesgos y puntos únicos de fallo

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Un solo host/disco | Pérdida total | Backups 3-2-1; infra reproducible desde Git |
| Corte de luz / conexión doméstica | PRO caído | SAI; Tailscale reconecta solo; 4G de respaldo opcional; `restart` policies; apagado limpio por SAI (NUT) |
| Compromiso del panel → root | Total | Executor con allowlist, sin socket en la API, 2FA, solo tailnet |
| Runner CI comprometido | PRO | Runners GitHub o efímeros aislados; despliegue pull por digest |
| Docker publicando puertos saltando el firewall | Exposición | Bind a 127.0.0.1 + `DOCKER-USER` |
| Secreto en repo | Fuga | gitleaks + SOPS + push protection |
| Disco lleno (logs/imágenes) | Caída | Rotación (`json-file max-size`), retención Loki/Prom, `docker system prune` semanal, alerta al 80 % |
| Migración de BD irreversible | Sin rollback | Expand/contract, backup previo automático |
| Backup nunca probado | Falso confort | Restauración trimestral en PRE (automatizada) |
| Tailscale como dependencia | Pérdida de acceso | Acceso físico/consola; SSH LAN de emergencia; Headscale/WireGuard como plan B |
| PRE agota recursos de PRO | Degradación | cgroup slice con topes, prioridades, PRE apagado por defecto |
| Datos personales (RGPD) en apps comerciales | Legal | Cifrado en reposo (LUKS) + en backup, registro de tratamientos |

Notar el punto: **LUKS** cifra el disco pero exige desbloqueo tras reinicio (Dropbear-initramfs o TPM). Decide según el riesgo de robo físico.

## 11. Recuperación ante desastres

- **Qué se respalda:** `/srv/data`, volcados lógicos de BD (consistentes), `/srv/secrets` cifrados (o solo la clave age), configuración Tailscale/Caddy (ya en Git).
- **Cómo:** `restic` diario a (1) disco externo local y (2) almacenamiento remoto barato (Backblaze B2 / Hetzner Storage Box). Cifrado por defecto. Retención `--keep-daily 7 --keep-weekly 4 --keep-monthly 12`.
- **BD:** `pg_dump`/`mysqldump --single-transaction` previo a `restic`; para BD grande, binlog/WAL archivado (PITR) más adelante.
- **Objetivos iniciales:** RPO 24 h (apps pequeñas), RTO 2-4 h.
- **Runbook de reconstrucción:** Debian limpio → `bootstrap.sh` (Docker, nftables, Tailscale, SOPS) → clonar `app-hub` → restaurar secretos y `restic restore` → `docker compose up` PRO.
- Prueba automática mensual: restaura el último backup en PRE y ejecuta smoke tests.

Ejemplo `restic` (systemd timer o cron):

```bash
#!/usr/bin/env bash
set -euo pipefail
export RESTIC_REPOSITORY=/srv/backups/restic   # y otro: b2:bucket:servidor
export RESTIC_PASSWORD_FILE=/srv/secrets/restic.pass

docker exec libreria-pro-db sh -c 'mysqldump --single-transaction -uroot -p"$(cat /run/secrets/db_root)" --all-databases' \
  | gzip > /srv/data/pro/libreria/dump/all.sql.gz

restic backup /srv/data/pro /srv/data/platform --exclude-caches
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune
restic check --read-data-subset=5%
```

## 12. Configuración de ejemplo

### 12.1 Caddyfile

```caddyfile
{
  auto_https disable_redirects
  servers { trusted_proxies static private_ranges }
}

(sec) {
  header {
    Strict-Transport-Security "max-age=31536000"
    X-Content-Type-Options nosniff
    Referrer-Policy strict-origin-when-cross-origin
    -Server
  }
}

# Panel (solo accesible por Tailscale, puerto 443)
{$TS_HOSTNAME}:443 {
  import sec
  tls { get_certificate tailscale }
  bind {env.TAILSCALE_IP}
  reverse_proxy panel:80
  handle_path /api/* { reverse_proxy api:8090 }
}

# Cada app, su puerto (solo tailnet)
{$TS_HOSTNAME}:9443 {
  import sec
  bind {$TAILSCALE_IP}
  tls { get_certificate tailscale }
  reverse_proxy libreria-pro-spa-1:8080
}
```

### 12.2 Compose de una app (patrón)

```yaml
name: ${APP}-${ENV}
services:
  app:
    image: ${IMAGE}                    # ghcr.io/org/app@sha256:...
    restart: ${RESTART:-unless-stopped}
    user: "10001:10001"
    read_only: true
    tmpfs: [/tmp]
    cap_drop: [ALL]
    security_opt: ["no-new-privileges:true"]
    mem_limit: ${MEM:-512m}
    cpus: ${CPUS:-1.0}
    pids_limit: 256
    environment: { SPRING_PROFILES_ACTIVE: "${ENV}" }
    secrets: [db_password]
    networks: [front, back]
    healthcheck:
      test: ["CMD", "wget", "-qO-", "http://localhost:8080/actuator/health/readiness"]
      interval: 15s
      retries: 5
    logging: { driver: json-file, options: { max-size: "10m", max-file: "3" } }
    labels: { platform.app: "${APP}", platform.env: "${ENV}" }

  db:
    image: mysql:8.4
    networks: [back]
    volumes: ["/srv/data/${ENV}/${APP}/db:/var/lib/mysql"]
    healthcheck: { test: ["CMD","mysqladmin","ping","-h","localhost"], interval: 10s, retries: 10 }

networks:
  front: { name: "${ENV}_${APP}_front" }
  back:  { name: "${ENV}_${APP}_back", internal: true }

secrets:
  db_password: { file: /srv/secrets/${ENV}/${APP}/db_password }
```

### 12.3 Nftables mínimo

```nft
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iif lo accept
    iifname "tailscale0" accept
    ip protocol icmp accept
  }
}
```
(Sin puertos abiertos en la interfaz WAN: todo entra por Tailscale, que es una conexion saliente.)

### 12.4 Prometheus: alertas esenciales

```yaml
groups:
- name: host
  rules:
  - alert: DiscoLleno
    expr: node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes < 0.15
    for: 10m
  - alert: ContenedorCaido
    expr: time() - container_last_seen{label_platform_env="pro"} > 60
    for: 2m
  - alert: TemperaturaAlta
    expr: node_hwmon_temp_celsius > 85
    for: 5m
  - alert: BackupAntiguo
    expr: time() - backup_last_success_timestamp > 90000
```
Notificaciones: Alertmanager → **ntfy** (self-hosted, gratis) o Telegram.

## 13. Fases (qué es imprescindible y qué es opcional)

| Fase | Contenido | Tipo |
|---|---|---|
| **0. Base** (1 fin de semana) | Debian, SSH por clave, nftables, unattended-upgrades, Docker, Tailscale, estructura `/srv`, repo `app-hub` | **Imprescindible** |
| **1. Datos a salvo** | restic (disco externo + nube), volcados de BD, SOPS+age, prueba de restauración | **Imprescindible** (¡antes de producción real!) |
| **2. Entrada** | Caddy + HTTPS (certificados de Tailscale, un puerto por app), PRE/PRO separados por Compose y redes | **Imprescindible** |
| **3. Observabilidad mínima** | node_exporter + cAdvisor + Prometheus + Grafana + Alertmanager→ntfy; luego Loki | **Imprescindible (versión ligera)** |
| **4. CI/CD** | Workflows (test→build→Trivy→GHCR→PRE→aprobación→PRO), despliegue por digest, rollback | **Imprescindible** |
| **5. Panel v2** | Executor + socket-proxy, historial, rollbacks, métricas/log en vivo (SSE), PRE on/off, RBAC y auditoría | **Imprescindible (es tu producto)** |
| **6. Servicios cloud** | Postgres compartido, NATS, Garage/S3 — **uno a uno, cuando una app lo pida** | Opcional/bajo demanda |
| **7. Identidad** | Zitadel/Keycloak (OIDC) para SaaS y multiusuario | Opcional |
| **8. Endurecimiento** | CrowdSec, auditd, LUKS, runner efímero aislado, escaneo semanal | Opcional recomendado |
| **9. Registro propio, OpenBao, Headscale** | Solo si hay motivo | Opcional |
| **10. Escalado** | 2.º nodo, K3s, almacenamiento distribuido, híbrido AWS | Futuro |

Orden de rentabilidad: **1 (backups) → 0 → 2 → 4 → 3 → 5**. Hoy tu mayor riesgo, según `PENDIENTE.md`, es no tener backups activos.

## 14. Estrategia de crecimiento

Señales para pasar al siguiente nivel:

| Señal | Acción |
|---|---|
| RAM >80 % sostenida o servicios PRO afectados | Más RAM o 2.º mini PC dedicado a PRE/CI |
| Necesitas tolerar caída de un host | 2 nodos + **K3s** (con tu catálogo ya declarativo: Compose → manifests/Helm con `kompose` o a mano), Traefik/Caddy ingress, Longhorn solo si necesitas volúmenes replicados; mejor BD gestionada fuera |
| BD crece o es crítica | Postgres con replicación (CloudNativePG en K3s) o **RDS/Aurora** |
| Almacenamiento crece | Garage clusterizado (3 nodos) o S3 real |
| Una app SaaS crece | Mover **solo esa app** a AWS (ECS Fargate + RDS + S3); el resto sigue en casa. Por eso: S3 API, OIDC, SQL, 12-factor |
| Más equipo | OIDC centralizado, RBAC fino, entornos efímeros por PR |

El panel ya tiene `Application/Environment/Deployment` como dominio. Añade un puerto `RuntimePort` con implementaciones `ComposeRuntime` (hoy), `K3sRuntime` y `EcsRuntime`: cambias el adaptador, no el panel ni las apps.

## 15. Siguiente paso concreto (para tus repos actuales)

1. Activar los backups de `libreria-punto-aparte` + restic fuera del equipo (Fase 1).
2. ~~Quitar el `docker.sock` directo de `mic-appadministration`~~ (hecho: executor propio; `docker-socket-proxy` solo para Alloy).
3. Mover `restart` policies/límites/`cap_drop` a un patrón común en `app-hub/apps/*/compose.yaml`.
4. Añadir workflow de imagen a GHCR + despliegue por digest a PRE, con aprobación para PRO.
5. Prometheus + Grafana + alertas de disco/contenedor caído.

## 16. Estado de implementación

Mapa de cada pieza a su ruta en este repo. «Verificado» = comprobado con herramientas en contenedores (Docker), no en un
Debian real. **Nada de lo siguiente se ha probado todavía en un Debian físico/VM**: ver la lista final.

| Pieza | Ruta | Estado |
|---|---|---|
| Contrato de la API (v1.3.0) | `platform/openapi.yaml` | Validado (`openapi-spec-validator`, 48 `operationId` únicos). mic implementa 1.2.0 parcial: **falta** token CI en `GET operación`/`rollback`, `Operation.rolledBackTo` y bearer en el webhook |
| Catálogo y esquema | `apps/*/app.yaml`, `apps/app.schema.json`, `scripts/validate-catalog.py` | Validado (2 apps) |
| Panel: spa + mic + executor | `apps/appadministration/compose.yaml`, `README.md` | `docker compose config` OK; healthchecks y secretos alineados con los repos mic/executor/spa (leídos, no arrancados) |
| Librería (api + spa + MySQL) | `apps/libreria-punto-aparte/compose*.yaml` | `config` OK PRO y PRE (`cgroup_parent: pre.slice`, red `edge`, etiquetas) |
| Finance (api + spa + MySQL, solo tailnet) | `apps/finance/compose*.yaml`, `platform/edge/sites/finance-*.caddy` | `config` OK PRO y PRE; no arrancado (imagenes pendientes) |
| Plantillas de targets Prometheus | `platform/monitoring/prometheus-targets.example/`, `apps/*/prometheus-target.example.yml` | YAML válido; no scrapeado |
| Caddy (edge) | `platform/edge/` (`Caddyfile`, `sites/*.caddy`, `compose.yaml`) | `caddy validate` OK con la imagen xcaddy (`rate_limit`, `get_certificate tailscale`; sin tailscaled no se prueba la emision); SSE sin buffering ni compresión configurado, no probado en vivo |
| Monitorización | `platform/monitoring/` | `promtool check rules` y `amtool check-config` OK; `compose config` OK |
| Alertas hacia mic | `platform/monitoring/alertmanager/alertmanager.yml` | Bearer desde fichero; receptor ntfy documentado (comentado) |
| Backup / restauración | `platform/backup/{backup,restore,restore-test}.sh`, timers | shellcheck limpio; volcado MySQL con `MYSQL_ROOT_PASSWORD_FILE` y Postgres; nunca ejecutado contra contenedores reales |
| Host Debian | `platform/host/` (`bootstrap.sh`, `prepare-dirs.sh`, `platform-up.sh`, nftables, sshd, systemd, `pre.slice`) | shellcheck limpio; `nft -c`, `sshd -t` y units sin ejecutar |
| Secretos | `platform/secrets/` (`secrets-sync.sh` con `.owner`/`.mode`, `gen-secret.sh`) | shellcheck limpio; sin probar con `sops` real |
| Despliegue y CI/CD | `scripts/deploy.sh`, `scripts/smoke-test.sh`, `scripts/wait-healthy.sh`, `.github/workflows/*`, `docs/cicd.md` | shellcheck limpio; flujo contra API real sin probar |
| Registro opcional (Zot) | `platform/registry/` | Sin cambios; no usado (GHCR) |
| Runbooks | `docs/runbooks/` | Escritos; no ensayados |

### NO verificado en Debian real

- `bootstrap.sh` completo (apt, Docker, Tailscale, sysctl, journald, unattended-upgrades), `prepare-dirs.sh` y la carga de nftables sin perder SSH.
- `platform.service` / `platform-up` arrancando monitorización, apps PRO y Caddy tras un reinicio; orden de dependencias y nombres de contenedor reales (`appadministration-spa-1`, `libreria-pro-spa-1`...).
- `cgroup_parent: pre.slice` con el driver de cgroups real del daemon (se asume systemd + cgroup v2 por defecto de Debian) y el efecto del tope de `pre.slice`.
- Permisos de los secretos como ficheros bind (`.owner`/`.mode`): lectura por mysql (999), API (10001), mic (10001), executor (10002), Alertmanager (65534); `docker exec` de `backup.sh` leyendo `db_root_password`.
- Que `docker compose` dentro del executor (con `/srv/secrets` montado solo lectura) valide/levante los despliegues de las apps con las mismas rutas absolutas del host.
- Interoperabilidad mic ↔ executor ↔ spa en ejecución (healthchecks, SSE a través de Caddy y Tailscale, tokens), y `smoke_test.py`.
- Alertmanager → mic con bearer (mic aún no lo implementa) y la plantilla `alertmanager` de ntfy.
- Backup restic completo + `restore-test.sh`, y el endpoint de métricas `textfile`.
- Emision real de certificados por tailscaled desde el contenedor de Caddy (socket montado) y las reglas de rate limit.
