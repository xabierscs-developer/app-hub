# GymTrackingAI

En la rama `feat/seguimiento-fitness`, abre **Ejercicios** tras iniciar sesión.
En `/ejercicios` puedes buscar por nombre, filtrar por modalidad, equipo y grupo
muscular o crear ejercicios privados. ADMIN puede compartir ejercicios con
todos y archivar los globales. Archivar oculta el ejercicio para nuevas
selecciones y conserva las referencias existentes.

Aplicación fitness multiusuario en desarrollo, con backend `mic-gymtrackingai`
y frontend `spa-gymtrackingai`. Este directorio es el punto de entrada transversal.

**Fases 1 a 5 completadas en la rama de trabajo.** Ya se puede planificar y
registrar actividad en `/entrenar`, recuperar borradores sin conexión y consultar
métricas en `/progreso`. Quedan las fases 6 a 9, la integración de las PR y el
despliegue. Consulta el [plan actualizado](implementation.md#estado-de-implementación)
y la [matriz de requisitos](docs/requirements-matrix.md).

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

Abre http://localhost:13000. El registro permanece cerrado hasta su apertura por
un ADMIN. Crear el primer ADMIN mediante el comando no web de
[operación de identidad](docs/identity-operations.md). `/estado` muestra la API.
Mailpit está en http://localhost:18025 y recibe los correos locales. La IA sigue
inactiva. Los datos se conservan en `gymtrackingai-dev` mediante un volumen
nombrado. `stop`/`start` o `restart` conservan datos; `down -v` los borra.

El puerto 18080 solo sirve la API local para desarrollo. Actuator 9090 permanece
interno. No se usa un dominio, SMTP o clave IA real para este arranque.

## Verificar

```sh
cd mic-gymtrackingai
./mvnw -B verify                        # Docker disponible: Testcontainers PostgreSQL
cd ../spa-gymtrackingai
npm ci
npm run check
cd ../app-hub
python3 apps/gymtrackingai/scripts/verify-contracts.py
```

Se han verificado los recorridos actuales con Playwright en escritorio y móvil.
Consulta las [ejecuciones por fase](docs/verification.md) y las condiciones de
las pruebas de identidad con Mailpit. Falta el recorrido integral de entrega.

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

1. Revisar las PR de los repos remotos y publicar las imágenes mediante el pipeline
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

El primer ADMIN se crea por consola, sin contraseña predeterminada. Preparar
también smtp_password y outbox_encryption_key con los permisos de secretos
indicados en docs/identity-operations.md; APP_PUBLIC_URL debe fijarse al origen
HTTPS de cada entorno. No se ha configurado SMTP real, publicado imágenes ni
activado PRE/PRO.

Ramas de los repos nuevos: `main` → `develop` → `feat/...`; PR dirigidas a
`develop`. La PR de integración inicial está en
https://github.com/xabierscs-developer/app-hub/pull/6. Los repos nuevos tienen main y develop publicados; las PR de base e identidad
se dirigen a develop, sin fusionar ni desplegar automáticamente.

Documentación: docs/repository-review.md, docs/architecture/decisions.md,
docs/requirements-matrix.md y docs/verification.md.

PR de backend: https://github.com/xabierscs-developer/mic-gymtrackingai/pull/1

PR de frontend: https://github.com/xabierscs-developer/spa-gymtrackingai/pull/1
