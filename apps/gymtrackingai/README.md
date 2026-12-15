# GymTrackingAI

Aplicación fitness multiusuario en desarrollo, con backend `mic-gymtrackingai`
y frontend `spa-gymtrackingai`. Este directorio es el punto de entrada transversal.

**Estado actual: fase 1, base y contratos. No está lista para uso fitness ni para
producción.** Consulta docs/verification.md y docs/requirements-matrix.md para
comandos realmente ejecutados y alcance pendiente. Los criterios de las fases
2–9 siguen siendo obligatorios; no se han sustituido por pantallas simuladas.

## Estructura requerida en una máquina limpia

```text
workspace/
  app-hub/apps/gymtrackingai/
  mic-gymtrackingai/
  spa-gymtrackingai/
```

Requisitos: Docker Engine y Compose 2.24+, Git. Para pruebas sin contenedores de
build: Java 21 y Node 24.22.3. Maven lo instala el wrapper validando su checksum.
Reserva al menos 10 GB libres para construir; con Docker VFS conviene construir
por separado y liberar caché no utilizada antes de arrancar (ver verification.md).

Desde la carpeta con los tres repositorios:

```sh
docker compose -f app-hub/apps/gymtrackingai/compose.dev.yaml up --build --wait
```

Abre http://localhost:13000. El frontend muestra el estado real de la API; el
registro y la IA están desactivados. Mailpit está en http://localhost:18025 y no
recibe correos de esta fase. Los datos se conservan en `gymtrackingai-dev` mediante
un volumen nombrado. `stop`/`start` o `restart` conservan datos; `down -v` los borra.

El puerto 18080 solo sirve la API local para desarrollo. Actuator 9090 permanece
interno. No se usa un dominio, SMTP o clave IA real para este arranque.

## Verificar

```sh
cd mic-gymtrackingai
./mvnw -B verify                        # Docker disponible: Testcontainers PostgreSQL
cd ../spa-gymtrackingai
npm ci
npm run check
npx playwright install chromium
E2E_BASE_URL=http://127.0.0.1:13000 npm run test:e2e
cd ../app-hub
python3 apps/gymtrackingai/scripts/verify-contracts.py
```

Comprobaciones portables desde app-hub:
`bash apps/gymtrackingai/scripts/check.sh`; si E2E_BASE_URL está definido también
ejecuta Playwright. Smoke del arranque local:
`python3 apps/gymtrackingai/scripts/smoke.py http://127.0.0.1:13000`.

El contrato canónico es openapi.yaml. Tras cambiarlo: copia a
mic-gymtrackingai/src/test/resources/openapi.yaml y spa-gymtrackingai/api/openapi.yaml,
revisa los cambios, actualiza specSha256 en api-contract.json y ejecuta
`npm run api:generate`. Los builds no requieren acceder a otro repo por red.

## Integración futura en la plataforma privada

Catálogo `gymtrackingai`, despliegues `gymtrackingai:pre` / `gymtrackingai:pro`.
Compose de producción no construye: exige las dos imágenes por digest.
Registro e IA permanecen cerrados y no hay credenciales predeterminadas ni
endpoint de bootstrap. No hay workflow de publicación/despliegue automático.

Cuando se superen las fases pendientes:

1. Crear los repos remotos y revisar/publicar las imágenes mediante el pipeline
   de app-hub. Copiar .env.pro.example / .env.pre.example y fijar los digest reales.
2. Crear `/srv/data/<env>/gymtrackingai/postgres` con propietario `70:70`
   (postgres Alpine), modo 0700. Crear `/srv/secrets/<env>/gymtrackingai/db_password`
   con contraseña aleatoria, propietario/grupo que permita lectura por UID 70 y
   UID 10001, sin lectura pública: grupo dedicado `SECRETS_GID` (20000 por defecto),
   archivo root:20000 modo 0640 y directorios root:20000 modo 0750. Compose añade
   ese grupo suplementario a ambos servicios. No usar 0644.
3. La API lee DB_PASSWORD con Spring configtree. Las imágenes no contienen secretos.
   El backup de plataforma descubre PostgreSQL por `platform.backup=postgres`.
4. Preparar copias de caddy/*.example como `.caddy` en platform/edge/sites y fusionar
   edge.override.yaml con el Compose del edge. Puertos propuestos 10443/10444,
   solo Tailscale. Ajustar ACLs de clientes/CI. No abrir puertos WAN.
5. Validar `docker compose config`, catálogo y Caddy antes de recargar.
   Añadir PRO_APPS/autostart solo cuando el producto esté validado. No aplicar
   infraestructura automáticamente como parte de esta fase.

No se ha creado un primer ADMIN: su comando interactivo, configuración SMTP,
proveedores/cuotas y apertura de registro son entregables de las fases 2 y 6.
Las variables futuras están inventariadas en .env.example; aún no las consume
el backend salvo las marcadas como activas. No se promete que configurarlas
habilite funciones todavía inexistentes.

Documentación: docs/repository-review.md, docs/architecture/decisions.md,
docs/requirements-matrix.md y docs/verification.md.
