# Arquitectura de una aplicación

Este documento reúne las decisiones de plataforma para trabajar desde App Hub y los proyectos nuevos. No hace falta abrir otros repositorios de aplicaciones.

## Identidad y aislamiento

| Elemento | Convención para agenda |
|---|---|
| Id estable y carpeta generada | agenda y apps/agenda |
| Repositorios configurables | propietario/mic-agenda y propietario/spa-agenda |
| Proyecto Compose y deploymentId | agenda-pre y agenda:pre, equivalentes en pro |
| Imágenes de catálogo | ghcr.io/propietario/mic-agenda y ghcr.io/propietario/spa-agenda |
| Variables | AGENDA_API_IMAGE y AGENDA_SPA_IMAGE con repo@sha256 y 64 cifras hexadecimales |
| Rutas del host | /srv/data/<entorno>/agenda y /srv/secrets/<entorno>/agenda |

El catálogo es apps/<id>/app.yaml. Declara imágenes y servicios de salud por entorno. Cada release sustituye el digest de un solo componente. Solo la plataforma usa selfManaged. PRE añade compose.pre.yaml, consume menos recursos y permanece parado al arrancar. PRO declara autostart. Revisa PRO_APPS en la configuración del host si debe arrancar con platform-up.

## Red y ejecución

1. La SPA escucha en 8080, sirve /healthz y publica un puerto libre de loopback por entorno. Solo ella conecta a edge. En Caddy usa el destino <id>-<entorno>-spa-1:8080 y limita la exposición a la red autorizada.
2. El proxy sustituye API_UPSTREAM al iniciar Nginx y conserva la ruta /api/<id>/v1/ completa. La API escucha en 8080 por la red front con alias <id>-api-<entorno>. El healthcheck GET /api/<id>/v1/health debe funcionar sin sesión y sin exponer datos internos.
3. Ambas imágenes incluyen wget, admiten UID 10001, raíz de solo lectura y escritura temporal en /tmp. Añade límites de CPU, memoria y procesos y conserva la rotación de logs. Prueba los Dockerfiles con esas restricciones.

## Persistencia y seguridad

Si se necesita BD, añade una red back interna exclusiva de API y BD, volumen por entorno y un healthcheck propio. Monta contraseñas mediante Docker secrets, lee las rutas con variables *_FILE y usa los UID de las imágenes para permisos. Declara platform.app, platform.env, platform.component y platform.backup=mysql o postgres en la BD. Añade migraciones, prueba restauración y verifica separación de datos PRE/PRO. Define autenticación y permisos de las operaciones en OpenAPI y prueba errores 401/403. Mantén los secretos fuera de ejemplos, clientes y logs.

## Alcance

El perfil automatizado es Spring Boot 3 con Maven y SPA TypeScript con npm en dos repositorios. Para otros stacks conserva las convenciones anteriores, selecciona el generador adecuado y adapta tests, imágenes y rutas. Para un solo servicio utiliza docs/templates/app.yaml y compose.yaml, elimina el componente ausente de images y health y ajusta la entrada de red y CI. Evita aplicar el generador de dos componentes a catálogos existentes.
