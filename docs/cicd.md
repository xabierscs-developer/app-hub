# CI/CD

Despliegue **pull-based por digest inmutable**: GitHub construye y publica la imagen en GHCR; el workflow entra al tailnet con una identidad efímera y pide a la API de administración (`POST /deployments/{id}/releases`) que despliegue ese digest. GitHub no tiene SSH ni credenciales del servidor.

## Flujo

```mermaid
flowchart LR
  PR[Pull request] --> T[test + quality]
  D[push develop] --> T2[test + quality] --> B1[build-image<br/>buildx, Trivy, SBOM, cosign] --> P1[deploy PRE + smoke]
  M[push main / tag vX.Y.Z] --> T3[test + quality] --> B2[build-image] --> P2[deploy PRE + smoke] --> A{{Aprobacion manual<br/>environment production}} --> P3[deploy PRO]
  P3 --> S{smoke PRO}
  S -- ok --> OK[fin]
  S -- falla --> RB[rollback a la release previa<br/>job en rojo]
  subgraph Tailnet
    API[admin API] --> EXE[executor] --> DK[(Docker)]
  end
  P1 & P2 & P3 -. tag:ci efimero .-> API
```

| Evento | Qué ocurre |
|---|---|
| Pull request | tests + CodeQL + gitleaks + dependency-review. Sin publicar ni desplegar |
| push `develop` | tests, calidad, imagen a GHCR (tags `sha-<12>` y `develop`), deploy automático a PRE |
| push `main` o tag `vX.Y.Z` | lo anterior + aprobación manual + deploy a PRO con comprobación y rollback |

`appadministration` (mic, spa, executor) solo tiene entorno PRO: `develop` construye y escanea; `main`/tag despliega a PRO con aprobación.

## Piezas (en este repo)

| Fichero | Función |
|---|---|
| `.github/workflows/build-image.yaml` | Reutilizable. Build con caché gha, Trivy (falla con CRITICAL/HIGH corregibles; excepciones en `.trivyignore` del repo llamador), push con SBOM + provenance, firma cosign keyless. Output `image` = `repo@sha256:…` |
| `.github/workflows/deploy.yaml` | Reutilizable. Environment, tailnet, release por digest, espera de la operación, smoke test, rollback en PRO |
| `.github/workflows/quality.yaml` | Reutilizable. CodeQL, gitleaks, dependency-review (`run-*: false` para desactivar, p. ej. repo privado sin Advanced Security) |
| `.github/workflows/validate.yaml` | CI de este repo: OpenAPI, Compose PRO/PRE, catálogo, shellcheck, actionlint, yamllint |
| `scripts/deploy.sh` | Mismo despliegue desde terminal (emergencia). `deploy.sh rollback <app> <env>` |
| `scripts/smoke-test.sh`, `scripts/wait-healthy.sh` | Comprobaciones HTTP / salud |

Cada repo de aplicación tiene `.github/workflows/ci-cd.yaml` que llama a los reutilizables con `xabierscs-developer/app-hub/.github/workflows/<x>.yaml@develop`. **Cuando sean estables, crea un tag (`v1.0.0`) en app-hub y cámbialo en los repos** (o fija a SHA). Las acciones de terceros usan etiqueta de versión mayor; para endurecer más, fíjalas por SHA de commit (Dependabot `github-actions` mantiene ambos formatos).

### Componentes de una misma app
`spa-libreriapuntoaparte` y `libreria-punto-aparte` despliegan sus imágenes a la **misma** app `libreria`. Cada llamada envía solo su imagen: `POST /deployments/libreria:pre/releases {"image":"ghcr.io/…/spa-libreriapuntoaparte@sha256:…"}`; el executor la asigna a la variable correcta comparando el `repo` con `images[]` de `apps/libreria-punto-aparte/app.yaml` y solo cambia esa variable. Las operaciones concurrentes de dos repos reciben `409`; `deploy.sh` reintenta (30 × 10 s).

### Idempotency-Key
El contrato exige formato UUID. `deploy.sh` lo deriva de `sha256(github.sha : env : repo-de-imagen)` formateado como UUID, así que reintentar el job no duplica la release y dos componentes del mismo commit no colisionan.

## Secretos y variables

| Nombre | Tipo | Dónde | Uso |
|---|---|---|---|
| `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` | secreto | repo (u organización) | OAuth client de Tailscale |
| `DEPLOY_TOKEN_PRE` | secreto | entorno `pre` | token CI con scope `release:pre` |
| `DEPLOY_TOKEN_PRO` | secreto | entorno `production` | token CI con scope `release:pro` |
| `HUB_READ_TOKEN` | secreto, opcional | repo | solo si app-hub es privado y el `GITHUB_TOKEN` no lo puede leer (PAT fine-grained, `contents:read` sobre app-hub) |
| `ADMIN_API_URL` | variable | entorno | `https://<TS_HOSTNAME>/api/administration/v1` (p. ej. `https://minipc.tail1234.ts.net/api/administration/v1`) |
| `SMOKE_URL` | variable | entorno | URL base del despliegue, host MagicDNS + puerto de la app: finance pre `https://<TS_HOSTNAME>:8444`, pro `https://<TS_HOSTNAME>:8443`; libreria pre `https://<TS_HOSTNAME>:9444`, pro `https://<TS_HOSTNAME>:9443` |
| `SMOKE_PATHS` | variable, opcional | entorno | rutas separadas por espacios (defecto `/`) |

Los secretos de PRO viven **solo** en el entorno `production`: un job de `pre` o de un PR no puede leerlos.

## Configuración paso a paso

### 1. Tailnet: tag, ACL y OAuth client
1. En la política de Tailscale (Access controls):
   ```json
   {
     "tagOwners": { "tag:ci": ["autogroup:admin"], "tag:server": ["autogroup:admin"] },
     "acls": [
       { "action": "accept", "src": ["tag:ci"], "dst": ["tag:server:443,8443,8444,9443,9444"] }
     ]
   }
   ```
   `tag:ci` solo llega a los puertos 443 (API admin) y 8443/8444/9443/9444 (smoke test) del servidor (Caddy → admin). Nada de SSH.
2. Settings → OAuth clients → *Generate*: scope **Keys → Auth keys: write**, tag `tag:ci`. Copia ID y secreto a los secretos `TS_OAUTH_CLIENT_ID` / `TS_OAUTH_SECRET`.
3. El nodo de la acción es **efímero** (desaparece al acabar el job).

### 2. Token CI en la plataforma
Con sesión de admin del panel (`POST /ci-tokens`, el secreto se muestra una sola vez):
```json
{ "name": "github-actions-libreria-pre", "scopes": ["release:pre"], "expiresAt": "2027-06-01T00:00:00Z", "deploymentIds": ["libreria:pre"] }
```
Crea **dos tokens separados**: uno `release:pre` limitado a `*:pre` y otro `release:pro` limitado a `libreria:pro` / `finance:pro` / `appadministration:pro`. Rota antes de `expiresAt`; revoca con `DELETE /ci-tokens/{id}`.

### 3. GitHub Environments (en cada repo de aplicación)
Settings → Environments:
- **`pre`**: sin revisores; variables `ADMIN_API_URL`, `SMOKE_URL`; secreto `DEPLOY_TOKEN_PRE`. Restringe *Deployment branches* a `develop`, `main` y tags `v*`.
- **`production`**: **Required reviewers** (tú u otro; activa *Prevent self-review* si hay más de una persona), *Deployment branches and tags* = `main` y `v*`; variables `ADMIN_API_URL`, `SMOKE_URL`; secreto `DEPLOY_TOKEN_PRO`. (Opcional: *Wait timer*.)
- Repo → Settings → Secrets: `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` (o a nivel de organización).
- Para reutilizables en repo privado: app-hub → Settings → Actions → General → *Access* → permitir a repos del propietario.
- Protección de rama `main`: PR obligatorio + checks `test` y `quality`.

### 4. Paquetes GHCR
La primera publicación crea el paquete privado; vincúlalo al repo (Package settings → *Connect repository*) y, para que el servidor haga `pull`, crea un PAT `read:packages` o hazlo público. El `docker login ghcr.io` vive en el host (no en CI).

## Rollback
- **Automático en PRO**: si la operación de release falla o el smoke test falla, el workflow llama a `POST /deployments/{id}/rollback` (vuelve al `previousImage` de la release vigente), espera la operación y deja el job en rojo.
- **Manual**: panel (Releases → rollback a una release concreta) o `ADMIN_API_URL=… DEPLOY_TOKEN=… scripts/deploy.sh rollback libreria pro`.
- Las migraciones de BD deben ser compatibles hacia atrás (expand/contract), si no el rollback de imagen no basta.
- PRE no revierte automáticamente (queda roto a la vista para depurar).

## Plataforma autogestionada (`appadministration`)
`environments.pro.selfManaged: true` en `apps/appadministration/app.yaml`. Semántica que debe respetar el executor:
- `stop`, `restart`, `pause`, `shutdown` y `deactivate` sobre este despliegue se **rechazan** (409) por la API normal; `capabilities: []`.
- Solo se acepta un **release controlado**: `POST /deployments/appadministration:pro/releases` con token `release:pro` (o sesión deployer), nunca varias operaciones a la vez, con digest nuevo; el executor recrea primero `executor` solo si cambió su imagen, después `mic` y `spa`, y mantiene la release previa para rollback.
- Mientras se recrea `mic`, la API deja de responder unos segundos: el sondeo de `deploy.sh` tolera respuestas vacías y espera hasta `OP_TIMEOUT`; el smoke test posterior confirma el resultado.
- Si el despliegue deja el panel inservible, la vía de emergencia es `DEPLOY_MODE=ssh scripts/deploy.sh appadministration pro <imagen@digest>` por el tailnet (o SSH en consola) o `docker compose` directamente en el host.

## Runner self-hosted (opcional)
GitHub-hosted es lo recomendado. Si hace falta un runner propio (builds largos, ARM), solo para **PRE y builds**, nunca para PRO:
- Repos privados, sin ejecutar PRs de forks; grupo de runners restringido a repos concretos.
- Efímero (`--ephemeral`), en VM o contenedor sin acceso al `docker.sock` del host, sin montar `/srv`, sin ruta de red a las redes `pro_*`/`plat` y con límites de CPU/RAM (slice `pre.slice`).
- Sin secretos de PRO en él: `deploy.yaml` acepta `runner:`, pero el job de PRO debe usar siempre `ubuntu-latest` (el entorno `production` es el único que ve `DEPLOY_TOKEN_PRO`).
- El nodo del runner entra al tailnet con `tag:ci` y la misma ACL mínima.

## Probar en local
```sh
make validate          # OpenAPI, Compose, catálogo, shellcheck, actionlint, yamllint (Docker)
ADMIN_API_URL=https://… DEPLOY_TOKEN=… GIT_SHA=$(git rev-parse HEAD) \
  scripts/deploy.sh libreria pre ghcr.io/xabierscs-developer/libreria-punto-aparte@sha256:…
```

## Contrato 1.3.0: token CI
`platform/openapi.yaml` 1.3.0 concede al `deployToken` (scope `release:pre` / `release:pro`, y `deploymentIds` si lo restringe) exactamente tres endpoints, sin CSRF:

| Endpoint | operationId | Rol equivalente |
|---|---|---|
| `POST /deployments/{id}/releases` | `createRelease` | deployer |
| `POST /deployments/{id}/rollback` | `rollbackDeployment` | deployer |
| `GET /apps/{appId}/environments/{environment}/operations/{operationId}` (el `Location` de ambos) | `getDeploymentOperation` | viewer |

Cualquier otro endpoint o entorno devuelve 403. Además, `Operation.rolledBackTo` (nuevo, opcional) indica que el executor ya revirtió una release fallida.

### Rollback sin duplicados
El executor revierte por sí mismo una release que falla (`rolledBackTo`). `deploy.sh` solo pide `POST .../rollback` si la operación termina en `failed` **sin** `rolledBackTo`; el workflow lo pide si falla el smoke test posterior (PRO). Con `ROLLBACK_ON_FAILURE=0` (PRE) no se hace ninguno. Con varios componentes en una misma ejecución, un fallo posterior no deshace los anteriores: revisa el estado en el panel.

### Pendiente en mic
`AccessInterceptor` de mic solo deja pasar hoy `POST /deployments/*/releases` al token CI (el resto da 403), `Operation` no expone `rolledBackTo` y el webhook de Alertmanager solo acepta `X-Signature`. Hasta que mic implemente 1.3.0, consultar la operación y el rollback con token CI fallarán (intervención manual) y, sin `rolledBackTo`, `deploy.sh` pediría un rollback explícito aunque el executor ya haya revertido.

## Contrato como contexto de build (spa-appadministration)

La imagen del panel genera el cliente de API dentro del Dockerfile. En CI el contrato llega como contexto git (`build-contexts: contract=https://github.com/xabierscs-developer/app-hub.git#develop:platform`). Si app-hub es privado, BuildKit necesita un token: define el secreto `GIT_AUTH_TOKEN` (PAT con lectura de contenido de app-hub) y pásalo al builder. Si `platform/openapi.yaml` cambia, hay que regenerar el cliente (`npm run api:generate -- --update-hash`); la huella `specSha256` de `api-contract.json` hace fallar el build si no coincide.
