# De catálogo a PRE y PRO

1. Revisa [alta de apps](../../../../docs/apps.md) y [CI/CD](../../../../docs/cicd.md). Añade la nueva ruta OpenAPI y las dos combinaciones Compose a Makefile y .github/workflows/validate.yaml con digests ficticios. Para comprobar el ejemplo localmente usa Docker Compose v2.

   ```bash
   cd apps/agenda
   export AGENDA_API_IMAGE=ghcr.io/example/api@sha256:$(printf '%064d' 0)
   export AGENDA_SPA_IMAGE=ghcr.io/example/spa@sha256:$(printf '%064d' 0)
   docker compose --env-file .env.pre.example -f compose.yaml -f compose.pre.yaml config --quiet
   docker compose --env-file .env.pro.example -f compose.yaml config --quiet
   ```

2. Prepara Dockerfiles para el usuario 10001, raíz de solo lectura y wget. Ambos servicios escuchan en 8080. Configura Nginx para servir /healthz y reenviar /api/ conservando la ruta a API_UPSTREAM mediante el alias por entorno. Comprueba la respuesta real de la API además de la salud de la SPA.
3. En cada repo adapta docs/templates/ci-cd.yaml con el mismo id, su propia imagen GHCR y lenguaje CodeQL. Sustituye el test provisional por compilación y pruebas reales (Maven verify o npm ci, typecheck, test y build). Configura los entornos, Tailscale y tokens CI con release:pre y release:pro limitados a sus deploymentIds.
4. Sincroniza el catálogo en el checkout que monta el executor. Prepara la red edge, sitios y puertos de Caddy según la exposición autorizada. Para datos persistentes sigue el patrón de redes privadas, secretos por archivo y copias de seguridad de las apps existentes. Nunca confirmes secretos ni .env reales en Git.
5. Antes del primer arranque rellena ambos valores de imagen por digest en cada entorno a partir de las imágenes publicadas. Una release individual solo cambia una variable. Verifica GET /v1/catalog con una sesión autorizada en App Administration (caché de 30 s). Comprueba GET /v1/deployments/agenda:pre/status y los logs en el panel. Si falta la app revisa el montaje y la validación del catálogo.
6. develop despliega en PRE. Comprueba salud, proxy y smoke test. Para PRO usa main o tag y la aprobación del entorno. Verifica agenda:pro y conserva los digests anteriores para rollback.
