# Desplegar ramas manualmente a PRE

## Diagnóstico previo

- Los cuatro componentes de Finance y Librería tenían `workflow_dispatch`, pero `image` solo aceptaba `push`: una ejecución manual no publicaba ni desplegaba.
- `spa-finance` no tenía `deploy-pre` y pasaba directamente de imagen a PRO. Ahora incluye PRE automático y la misma dependencia de promoción que los otros tres componentes.
- Finance ya tiene `finance-pre`, las dos imágenes en `app.yaml`, MySQL persistente y una SPA cuyo `API_UPSTREAM` se resuelve a `http://finance-api-pre:8080`. No necesita otra API URL en el build ni cambios del contrato OpenAPI.
- AppAdministration solo tiene PRO. Sus tres repositorios no necesitan cambios. El código actual de `AccessInterceptor` admite releases, rollback y consulta de operaciones con token CI; la advertencia anterior sobre falta de soporte 1.3.0 estaba obsoleta.
- GitHub devuelve `protected: false` para `develop` en los cuatro componentes. Los entornos PRE existentes (ambos backends y SPA de Librería) no tienen restricciones de ramas. SPA Finance no tiene entornos. Tampoco se observan entornos `production` en estos siete repositorios. Es necesario configurar las protecciones antes de usar los despliegues; el código no crea aprobaciones de GitHub.
- La conexión devuelve HTTP 403 al listar nombres de secretos y variables. No se han leído valores ni se puede confirmar su ubicación o alcance. Hay que verificarlos desde Settings.

## Diseño y límites de confianza

Se ejecuta `ci-cd.yaml` **desde `develop` protegido**, con `source-ref` como nombre de rama del propio repositorio. Solo se permiten `develop`, `feature/*`, `fix/*` y `bugfix/*`. El resolver exige propietario, nombre e ID numérico del repositorio oficial. Rechaza forks externos, upstream, tags, SHA libres y referencias de otro repositorio. GitHub clasifica el backend oficial de Librería como fork de shaocs16/libreria-punto-aparte. Solo se autoriza el repositorio xabierscs-developer/libreria-punto-aparte con ID 1494161466. Si un repositorio cambia de identidad, revisa el mapa en resolve-source.yaml antes de actualizar la referencia en los consumidores. Ejecutar el workflow directamente desde una feature falla antes de los tests y del despliegue. Quien lo ejecuta necesita permiso de escritura en Actions; permitir un prefijo no convierte en confiable cualquier código: revisa la rama antes de seleccionarla.

`resolve-source.yaml` comprueba la protección y el commit de `develop` y resuelve la rama protegida una sola vez. El backend E2E también se fija a un SHA protegido. Tests, CodeQL, gitleaks y construcción reciben ese SHA, aunque la rama avance después. Los tests existentes se mantienen; el E2E manual de la SPA Librería también debe pasar antes de publicar. Dependency review sigue limitado a PR, como antes.

`build-pre-image.yaml` construye con `contents:read`, sin login de registro, OIDC ni secretos de despliegue, y exporta un archivo OCI con SBOM y provenance. Skopeo extrae del OCI la imagen Linux para Trivy, con el umbral CRITICAL/HIGH corregibles y las excepciones del commit protegido de develop. Un runner nuevo descarga el artefacto de esa ejecución, lo publica con Skopeo conservando digests y lo firma con cosign. Ese runner nunca hace checkout ni ejecuta código de la rama. El artefacto se descarga por su ID inmutable, también al reintentar solo un publisher fallido. Caduca en un día; si ha expirado, iniciar una ejecución nueva completa. La única etiqueta publicada es `pre-sha-<SHA completo>-<run_id>-<attempt>`; no se escribe `develop`, `main` ni `latest`.

El job de deploy solo obtiene secretos del environment `pre`, toma scripts del mismo SHA revisado de App Hub que los workflows y envía `repo@sha256:…`, SHA y rama a la API. El resumen de Actions incluye rama, commit, imagen, entorno y resultado. PRO rechaza `workflow_dispatch`, requiere `push` de `main` o tag semántico y runner GitHub `ubuntu-latest`; la aprobación se configura en `production`.

Los consumidores fijan los reutilizables a un commit de app-hub. Para actualizarlos, revisa y cambia ese SHA en una PR. Actualiza también hub-ref en los tres jobs de despliegue. Protege develop en App Hub.

## Cambios por repositorio

| Repositorio | Archivos y resultado |
|---|---|
| app-hub | Nuevos `.github/workflows/resolve-source.yaml` , `build-pre-oci.yaml` y `build-pre-image.yaml`; guard, metadatos y resumen en `deploy.yaml`; checkout por SHA en `quality.yaml`; regresiones en `tests/test_manual_pre.py` y `validate.yaml`; identidad de release en `scripts/deploy.sh`; documentación en este fichero, `cicd.md`, `guia-despliegue.md` y README; `.gitignore` excluye caché Python |
| mic-finance | `.github/workflows/ci-cd.yaml`: selección validada de rama/SHA, tests y calidad del SHA, construcción/publicación aisladas, deploy manual solo PRE, secretos de deploy solo desde environments |
| spa-finance | Mismo flujo; contrato Finance como contexto de build y tests actuales; nuevo `deploy-pre` automático y dependencia PRE antes de PRO |
| libreria-punto-aparte | Mismo flujo manual del backend Finance, para `libreria:pre` |
| spa-libreriapuntoaparte | Mismo flujo de SPA, conservando el E2E manual y `backend-ref` como requisito antes de publicar |
| mic/spa/exec-appadministration | Revisados sin modificaciones; catálogo solo PRO y soporte actual de operaciones suficientes |

## Configuración manual obligatoria en GitHub

En cada uno de `mic-finance`, `spa-finance`, `libreria-punto-aparte` y `spa-libreriapuntoaparte`:

1. **Settings → Rules → Rulesets / Branches**: proteger `develop` y `main`, exigir PR, revisión y checks, bloquear force-push y borrado. Proteger `.github/workflows/**` mediante CODEOWNERS con aprobación obligatoria del responsable. Proteger también `develop` de app-hub. Restringir creación/actualización de tags `v*` a responsables de releases. Los workflows y los scripts privilegiados forman parte del código de confianza.
   - Activa un ruleset de ramas para `feature/**/*`, `fix/**/*` y `bugfix/**/*` (incluye las ramas de un solo nivel). Bloquea force-push y restringe creación y escritura a desarrolladores autorizados. No exijas merge en develop para escribir la rama de prueba. Verifica que GitHub devuelve `protected: true` tanto para develop como para cada rama objetivo. Revisa los commits antes de lanzarlos. Branch protection por sí sola no certifica el código.
   - Verifica en el repositorio local con `gh api 'repos/{owner}/{repo}/branches/feature%2Fnuevo-dashboard' --jq '[.name,.protected,.commit.sha]'`. Si no hay reglas efectivas, el resolver aborta antes del build.
2. **Settings → Environments → pre**: crear donde falte. En *Deployment branches and tags* elegir *Selected branches and tags* y añadir las ramas `develop`, `main` y los tags `v*`. No añadir `feature/*`, `fix/*` o `bugfix/*`: la rama de ejecución es `develop`, no la rama del artefacto. La protección de `develop` es necesaria; el resolver y el builder rechazan manuales si no está protegida.
3. En `pre`, crear secretos `DEPLOY_TOKEN_PRE`, `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET`. El token CI solo debe tener `release:pre` y `deploymentIds: [finance:pre]` o `[libreria:pre]`, según la aplicación. Mantener el login de GHCR de solo lectura en el servidor.
4. En `pre`, variables `ADMIN_API_URL` (base de la API de administración), `SMOKE_URL` (Finance `https://<TS_HOSTNAME>:8444`; Librería `https://<TS_HOSTNAME>:9444`) y `SMOKE_PATHS`. Para Finance usar `/ /healthz` (SPA). La disponibilidad de API y MySQL se comprueba por los healthchecks del executor/Compose: la readiness de API usa el puerto interno de gestión 8081, no expuesto por nginx. Librería debe conservar sus rutas de salud existentes.
5. **Environment production**: crear/verificar *Required reviewers* y las aprobaciones actuales, restringir a rama `main` y tags `v*`, variables de PRO y secretos `DEPLOY_TOKEN_PRO`, `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET`. Token con `release:pro` limitado al despliegue PRO de la aplicación. Usar revisores independientes y desactivar bypass cuando el plan de GitHub lo permita. Si el plan no permite estas protecciones, no habilitar PRO hasta disponer de una alternativa equivalente.
6. **Settings → Secrets and variables → Actions**: trasladar los tokens de deploy y las credenciales OAuth de Tailscale de repo/organización a sus environments. Eliminar las copias heredadas accesibles a las ramas. Es una condición de seguridad: las comprobaciones YAML no impiden que una rama modifique su propio workflow para pedir secretos de repositorio.
   En el bloque `secrets` de cada llamada a `deploy.yaml`, mapea explícitamente `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` y el `DEPLOY_TOKEN_PRE` o `DEPLOY_TOKEN_PRO` que corresponda. Declara sus valores en el entorno de GitHub donde los lee el job reutilizable.
7. Solo los tokens de lectura cruzada pueden quedar a nivel de repo: `HUB_READ_TOKEN` con `contents:read` exclusivamente sobre app-hub, y `BACKEND_READ_TOKEN` para el E2E de SPA Librería con lectura exclusivamente sobre su backend. Sin escritura, paquetes ni administración. Los checkout nuevos no persisten credenciales antes de ejecutar código. Si los repos son públicos y no se requieren, omitirlos.
8. **Settings → Actions → General**: permiso por defecto de `GITHUB_TOKEN` de lectura; permitir los reutilizables de app-hub (en app-hub privado, *Access* para estos repos). Los jobs declaran por separado `packages:write` e `id-token:write` solo al publicar; CodeQL mantiene `security-events:write` y `actions:read`. GHCR debe conceder al repo Actions escritura sobre su propio paquete, sin permisos sobre los demás.
9. Verificar los OAuth clients de Tailscale y ACL: identidad efímera `tag:ci` con acceso solo a API y puertos de smoke necesarios; sin SSH, Docker ni red de bases de datos. Preferir clientes distintos por entorno. Nunca dar al runner de build acceso al tailnet ni secretos PRO. Los jobs manuales usan runners GitHub efímeros.

Si un flujo anterior aún necesita credenciales de repositorio, configura primero ambos environments y comprueba la migración antes de retirar las copias. Para AppAdministration conservar solo `production`, sus aprobaciones y restricciones `main`/`v*`; no crear PRE. La ausencia observada de `production` requiere revisar esa configuración existente, no desplegar ni cambiar sus servicios desde esta implementación.

## Matriz de eventos

| Evento | Finance y Librería | AppAdministration |
|---|---|---|
| Push `feature/*`, `fix/*`, `bugfix/*` | Sin workflow automático ni deploy | Sin deploy automático |
| PR | Tests y controles existentes, sin publicar ni desplegar | Flujo existente |
| Manual desde `develop` protegido con `source-ref` autorizado | Tests, calidad, OCI, Trivy, GHCR, firma y PRE por digest | Flujo existente: tests/calidad, sin deploy |
| Manual ejecutado desde feature o main | Rechazado por resolver, sin deploy | Sin cambio |
| Push/merge `develop` | Tests, calidad, imagen y PRE automático | Construcción, sin deploy |
| Push/merge `main` o tag `vX.Y.Z` | Imagen → PRE → aprobación `production` → PRO | PRO con aprobación, sin PRE |
| Manual con rama objetivo `develop` | Restaura ese commit de develop en PRE | No aplica |

## Uso por interfaz y CLI

Primero integrar app-hub y completar la configuración anterior. Después integrar las PR de los cuatro componentes hacia `develop`. No es necesario integrar cambios de AppAdministration.

1. En el repositorio del componente, crear una rama desde develop actualizado:

   ```bash
   git fetch origin develop
   git switch --no-track -c feature/nuevo-dashboard origin/develop
   # editar, probar y hacer commit
   git push -u origin feature/nuevo-dashboard
   ```

2. En **Actions → ci-cd → Run workflow**, seleccionar **Use workflow from: develop**. En **source-ref** introducir `feature/nuevo-dashboard`; ejecutar. En SPA Librería, `backend-ref` selecciona el backend usado solo en E2E (no despliega ese backend).
3. Esperar los jobs `source`, `test`, `quality`, `manual-image` y `manual-pre` (también `e2e` en SPA Librería). Abrir el resumen y registrar SHA e imagen. Probar la URL PRE desde la tailnet.
4. Para repetir, subir el siguiente commit y ejecutar de nuevo. Reintentar solo un job posterior a source reutiliza el SHA resuelto. Repetir todos los jobs ejecuta el resolver otra vez. Para seleccionar un commit nuevo usar otra ejecución.

Equivalente con GitHub CLI (los comandos siguientes son instrucciones, no se ejecutan durante la implementación):

```bash
# Solo frontend Finance; backend y MySQL conservan sus versiones/datos.
gh workflow run ci-cd.yaml -R xabierscs-developer/spa-finance \
  --ref develop -f source-ref=feature/nuevo-dashboard

# Solo backend Finance.
gh workflow run ci-cd.yaml -R xabierscs-developer/mic-finance \
  --ref develop -f source-ref=fix/calculos

# Librería: backend de E2E independiente del desplegado.
gh workflow run ci-cd.yaml -R xabierscs-developer/spa-libreriapuntoaparte \
  --ref develop -f source-ref=feature/catalogo -f backend-ref=develop

# Consultar ejecución y sus jobs; copiar RUN_ID de la lista.
gh run list -R xabierscs-developer/spa-finance --workflow ci-cd.yaml --limit 5
gh run view RUN_ID -R xabierscs-developer/spa-finance
gh run watch RUN_ID -R xabierscs-developer/spa-finance --exit-status

# Restaurar develop en PRE; repetir para cada componente que se quiera restaurar.
gh workflow run ci-cd.yaml -R xabierscs-developer/spa-finance \
  --ref develop -f source-ref=develop
```

Para cambios coordinados, desplegar primero un backend compatible con el frontend vigente; esperar sus pruebas y smoke y después desplegar el frontend. Para cambios incompatibles usar expand/contract. Se conserva un PRE compartido por aplicación: avisar al equipo antes de usarlo, porque otro despliegue reemplaza el componente seleccionado. No hay entornos por rama ni una transacción conjunta de frontend y backend.

Para consultar la versión **actual**, usar el panel de AppAdministration → aplicación → PRE → componentes/releases. El resumen de Actions acredita lo que desplegó esa ejecución, pero puede haber despliegues posteriores. Consultar rama, gitSha e imagen/digest en la release y contrastarlos con el resumen.

Para rollback selecciona en el panel una release exitosa del mismo componente y comprueba su repo y digest. La orden genérica `scripts/deploy.sh rollback finance pre` usa el historial del despliegue completo. Si se han intercalado releases de API y SPA comprueba la imagen anterior antes de usarla. Para volver al código de develop se recomienda la ejecución manual con `source-ref=develop`. Ningún rollback de imagen revierte migraciones o datos; los cambios de esquema deben ser compatibles hacia atrás.

Para promocionar, abrir PR de la feature a `develop`, superar CI e integrar mediante el proceso habitual. Comprobar PRE automático y después promover a `main`/tag por el flujo de release existente, con PRE y aprobación de `production`. El workflow manual nunca promueve directamente a PRO.

## Independencia, concurrencia e idempotencia

Cada componente envía **una** imagen a `finance:pre` o `libreria:pre`. El executor conserva el resto del estado en su override, hace pull de esa imagen y `compose up --no-build --wait` sin forzar recreaciones. No se ejecutan `down`, borrado de volúmenes, cambios de MySQL o restauraciones de datos. Si el estado persistido del executor está vacío se usarán las otras imágenes de `.env.pre`: comprobarlo antes del primer despliegue. Compose puede arrancar dependencias que estén paradas; no garantiza que un PRE apagado permita arrancar solo la SPA.

GitHub concurrency serializa los despliegues por app/entorno **dentro de cada repo**. Entre repos, la API/executor mantiene el bloqueo del despliegue y el cliente reintenta los 409 (30 × 10 s). Este bloqueo no abarca los smoke posteriores ni garantiza orden entre repos: ejecutar secuencialmente los cambios coordinados. GitHub no garantiza FIFO y puede reemplazar un job pendiente del mismo grupo.

La clave de release se deriva de SHA, entorno, imagen completa y `DEPLOY_REQUEST_ID` (run_id + attempt). Release y rollback incluyen esa identidad. Los reintentos HTTP conservan la clave; una ejecución nueva puede restaurar un SHA/digest desplegado anteriormente. Sin identidad de ejecución explícita, el uso desde terminal sigue siendo determinista por SHA + entorno + imagen.

PRE no pide un rollback adicional al fallar; el executor puede restaurar automáticamente la imagen previa si falla su operación. Un smoke posterior fallido deja el job en rojo. PRO conserva su rollback tras fallo de smoke.

## Validación y límites

Las pruebas de `tests/test_manual_pre.py` ejecutan el guard real en Bash y el resolver real en Node con dobles de la API: matriz PRE/PRO, refs no autorizadas, protección de develop, SHA estable y cambio de rama. Un servidor HTTP local simula la API y comprueba la identidad de peticiones, el cuerpo de release y la restauración del mismo commit en otra ejecución. Se integran en `validate.yaml`. El job oci-pre de las PR de App Hub construye un Dockerfile mínimo con el mismo builder de solo lectura y valida el transporte local del OCI y Trivy. No invoca el publicador.

No se ejecutan workflows de despliegue, no se publican imágenes ni tags de producción y no se modifican datos o servicios activos durante la implementación. Una validación local no comprueba OAuth, scopes efectivos, aprobación de environments, pull del servidor o smoke real de la tailnet. El primer despliegue PRE debe comprobar esos puntos después de configurar GitHub.
