# finance

Finanzas personales (id de catalogo `finance`). **Privada: solo tailnet** (sin exposicion publica).
Contrato de la API propia: [`openapi.yaml`](openapi.yaml) (no usa ids de plataforma).

## Componentes

| Servicio | Imagen (variable) | Usuario | Redes | Notas |
|---|---|---|---|---|
| `spa` | `ghcr.io/xabierscs-developer/spa-finance` (`FINANCE_SPA_IMAGE`) | 101 | `front`, `edge` | nginx; sirve el frontend y proxea `/api/` a `app` (`API_UPSTREAM=http://finance-api-${ENV}:8080`, alias unico en `front`). Unico servicio publicado: `127.0.0.1:${APP_PORT}` -> 8080. `/healthz` |
| `app` | `ghcr.io/xabierscs-developer/mic-finance` (`FINANCE_API_IMAGE`) | 10001 | `front`, `back`, `edge` | API Spring Boot en 8080 y actuator en **8081** (`readiness`, `prometheus`; no publicado) |
| `mysql` | `mysql:8.4` | 999 | `back` (internal) | Etiqueta `platform.backup=mysql`; datos en `/srv/data/<env>/finance/mysql` |

Repos: `mic-finance` (API) y `spa-finance` (frontend); cada uno despliega solo su imagen a `finance:<env>`.

| Entorno | Proyecto | `APP_PORT` | URL (tailnet) | Reinicio |
|---|---|---|---|---|
| PRO | `finance-pro` | 8083 | `https://<TS_HOSTNAME>:8443` | `unless-stopped`, arranca con el sistema (`PRO_APPS`) |
| PRE | `finance-pre` | 8084 | `https://<TS_HOSTNAME>:8444` | `no`, bajo demanda, `pre.slice` |

## Variables (`.env.pro` / `.env.pre`, desde `*.example`)

| Variable | Descripcion |
|---|---|
| `ENV` | `pro` / `pre` |
| `FINANCE_API_IMAGE`, `FINANCE_SPA_IMAGE` | Imagenes por digest (las escribe el executor) |
| `FINANCE_ORIGIN` | Origen exacto del navegador (`https://<TS_HOSTNAME>:8443`; `:8444` en PRE); la API lo usa para CSRF/CORS |
| `FINANCE_ADMIN_EMAIL` | Email del usuario administrador inicial |
| `FINANCE_SEED_DEMO` | `false` en PRO. En PRE lo fuerza `compose.pre.yaml` a `true` |
| `APP_BIND`, `APP_PORT`, `EDGE_NETWORK`, `DATA_DIR`, `SECRETS_DIR`, `RESTART_POLICY` | Como en el resto de apps |
| `FINANCE_COOKIE_NAME` | Nombre de la cookie de sesion (defecto `finance_session`). En PRE lo fuerza `compose.pre.yaml` a `finance_pre_session` |

Las cookies del navegador no aislan por puerto: PRO y PRE comparten host (`<TS_HOSTNAME>`), por eso cada entorno usa un nombre de cookie distinto y no se pisan la sesion.

Fijas en el compose: `FINANCE_COOKIE_SECURE=true`, `FINANCE_BACKUP_DIR=/backups`, `FINANCE_MANAGEMENT_PORT=8081`, `DB_URL`, `DB_USER=finance`.

## Secretos (`/srv/secrets/<env>/finance/`, repo `app-hub-secrets`)

`db_password`, `db_root_password`, `admin_password` (distintos en PRO y PRE). En el repo de secretos:
`<env>/finance/{db_password,db_root_password,admin_password}.sops.yaml`, `.owner` = `999:10001`, `.mode` = `0440`,
y `.owner.admin_password` = `10001:10001`, `.mode.admin_password` = `0400` (solo la API lee la contrasena de admin).
La contrasena de admin solo se usa para crear el usuario inicial; cambiala desde la app y rota el secreto (ver `docs/runbooks/rotacion-de-secretos.md`).

## Directorios (`platform/host/prepare-dirs.sh`)

- `/srv/data/<env>/finance/mysql` `999:999`
- `/srv/data/<env>/finance/backups` `10001:10001` (exportaciones/copias de la API; PRO entra en el backup restic)

## Primer despliegue

1. `sudo ./platform/host/prepare-dirs.sh` y `secrets-sync.sh` con los tres secretos de cada entorno.
2. Copia `.env.pro.example` a `.env.pro` (y `.env.pre`) y ajusta `FINANCE_ORIGIN` y `FINANCE_ADMIN_EMAIL`. Las imagenes las escribe el executor.
3. Anade `finance:finance-pro` a `PRO_APPS` y `FINANCE_PRO_UPSTREAM` / `FINANCE_PRE_UPSTREAM` en `/etc/platform/platform.env` (ver `platform.env.example`); recrea Caddy.
4. Copia `prometheus-target.example.yml` a `/srv/data/platform/prometheus-targets/app-finance.yml`.
5. Crea los tokens CI (`docs/cicd.md`): `release:pre` con `deploymentIds: ["finance:pre"]` y `release:pro` con `["finance:pro"]`.
6. Push a `develop` en cada repo -> PRE; merge a `main` + aprobacion -> PRO. Comprueba `https://<TS_HOSTNAME>:8444/healthz`.

Desarrollo local: `compose.build.yaml` construye desde `../../../mic-finance` y `../../../spa-finance`.

## Datos demo

`FINANCE_SEED_DEMO=true` solo en PRE (forzado en `compose.pre.yaml`); PRO lo fija a `false` y la CI de este repo lo comprueba.
Nunca cargues datos demo en una BD de PRO.

## Backup y restauracion

`platform/backup/backup.sh` descubre `mysql` por `platform.backup=mysql` (volcado `--all-databases` con `db_root_password`) y respalda `/srv/data/pro/finance/backups`.
Procedimiento: [`docs/runbooks/restauracion-finance.md`](../../docs/runbooks/restauracion-finance.md).

## Rollback y migraciones (expand/contract)

El rollback de imagen (panel o `scripts/deploy.sh rollback finance pro`) NO revierte la base de datos. Por eso las migraciones de `mic-finance` deben ser compatibles hacia atras:

1. **Expand**: release N anade columnas/tablas nuevas (nullable o con default), sin borrar ni renombrar nada; N-1 sigue funcionando.
2. **Migrar/usar**: release N+1 empieza a usar lo nuevo.
3. **Contract**: solo en una release posterior, cuando ya no se puede volver a N-1, se eliminan columnas/tablas antiguas.

Nunca mezcles expand y contract en la misma release. Antes de una release con migracion destructiva, haz un backup manual (`systemctl start platform-backup`).
Como `spa` y `app` se despliegan por separado, mantén la API compatible con la SPA anterior durante, al menos, una release.

## Observabilidad

Prometheus: `finance-pro-app-1:8081/actuator/prometheus` (job `apps`, etiquetas `app=finance`). PRE no se declara (apagado = `AppTargetDown`).