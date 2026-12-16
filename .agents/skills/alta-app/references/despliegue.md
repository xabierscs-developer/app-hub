# De catálogo a PRE y PRO

1. GitHub Actions y Makefile detectan apps/*/openapi.yaml y las combinaciones Compose del catálogo. Ejecuta python3 scripts/validate-catalog.py y python3 scripts/validate-compose.py desde App Hub. Para comprobar un entorno por separado usa Docker Compose v2.

   ```bash
   cd apps/agenda
   export AGENDA_API_IMAGE=ghcr.io/example/api@sha256:$(printf '%064d' 0)
   export AGENDA_SPA_IMAGE=ghcr.io/example/spa@sha256:$(printf '%064d' 0)
   docker compose --env-file .env.pre.example -f compose.yaml -f compose.pre.yaml config --quiet
   docker compose --env-file .env.pro.example -f compose.yaml config --quiet
   ```

2. Prepara Dockerfiles para el usuario 10001, raíz de solo lectura y wget. Ambos servicios escuchan en 8080. Configura Nginx para servir /healthz y reenviar /api/ conservando la ruta a API_UPSTREAM mediante el alias por entorno. Comprueba la respuesta real de la API además de la salud de la SPA.
3. scripts/workflows.py de la skill instala .github/workflows/ci-cd.yaml en ambos repositorios sin sobrescribir personalizaciones. La API requiere pom.xml en la raíz y mvn verify con Java 21. La SPA requiere package-lock.json, typecheck, test y build con Node 22. Revisa los Dockerfiles y configura pre y production, ADMIN_API_URL, SMOKE_URL, TS_OAUTH_CLIENT_ID, TS_OAUTH_SECRET y DEPLOY_TOKEN_PRE/PRO con permisos limitados por entorno según [CI/CD](../../../../docs/cicd.md).
4. Verifica una vez la [instalación del temporizador](../../../../docs/runbooks/sincronizacion-catalogo.md). Tras integrar en develop, espera la validación de push y la recarga automática del executor antes de lanzar releases. Prepara la red edge, sitios y puertos de Caddy según la exposición autorizada. Para datos persistentes sigue la [guía de arquitectura](modelos.md).
5. Antes del primer arranque rellena ambos valores de imagen por digest en cada entorno a partir de las imágenes publicadas. Una release individual solo cambia una variable. Verifica GET /v1/catalog con una sesión autorizada en App Administration (caché de 30 s). Comprueba GET /v1/deployments/agenda:pre/status y los logs en el panel. Si falta la app revisa el montaje y la validación del catálogo.
6. develop despliega en PRE. Comprueba salud, proxy y smoke test. Para PRO usa main o tag y la aprobación del entorno. Verifica agenda:pro y conserva los digests anteriores para rollback.
