# Vigía en App Hub

Los despliegues `surveillance:pre` y `surveillance:pro` exponen la SPA de Vigía por HTTPS en la tailnet. Nginx sirve el cliente y pasa `/api/surveillance/v1/` íntegro a Axum. PostgreSQL y el volumen de vídeo quedan separados por entorno. El catálogo proporciona acciones de ciclo de vida, logs, estadísticas, releases por digest y rollback mediante App Administration.

## Preparación de PRE en Debian

1. Comprueba en Debian que los puertos TCP 8201/8202 de loopback y 10443/10444 de Tailscale estén libres. Caddy publica los puertos externos exclusivamente en `${TAILSCALE_IP}`. Aplica el Compose vigente de edge para añadirlos. La sincronización del catálogo solo relee ficheros, por lo que añadir puertos requiere recrear el servicio Caddy de edge.
2. Crea `/srv/data/pre/surveillance/postgres` con propietario `999:999`, y `/srv/data/pre/surveillance/media` con propietario `10001:10001`. Configura ambas rutas con permisos `0700` y capacidad acorde con la cuota. Crea `/srv/secrets/pre/surveillance/.env` a partir de `.env.pre.example`, con `VIGIA_ORIGIN` igual al origen HTTPS exacto.
3. En `/srv/secrets/pre/surveillance/`, instala `db_password`, `password_hash` y `camera_sources.json` como `root:10001` y `0440`. La contraseña de acceso se pasa por stdin a `vigia --hash-password`, que escribe el PHC Argon2id. Genera una contraseña PostgreSQL distinta a la contraseña de acceso. Para iniciar sin cámaras, usa `{}` en `camera_sources.json`.
4. Configura los entornos GitHub `pre` y `production`, sus variables y tokens CI siguiendo [PRE por rama](../../docs/manual-pre.md). Protege `develop`, `main`, las ramas de trabajo autorizadas y los tags `v*`. En `production` exige una revisión. Usa tokens de App Administration restringidos a `surveillance:pre` o `surveillance:pro`. Establece `SMOKE_URL` al origen de Vigía y `SMOKE_PATHS` a `/ /api/surveillance/v1/health`.
5. Confirma la [recarga del catálogo](../../docs/runbooks/sincronizacion-catalogo.md) después de integrar en develop. Antes del primer arranque provisiona las dos variables de imagen con digests publicados por CI. Cada release posterior sustituye el digest de un solo componente. Comprueba catálogo, estado, logs y métricas en App Administration. Para las métricas de aplicación, instala la [plantilla Prometheus](../../platform/monitoring/prometheus-targets.example/app-surveillance.yml) y habilita el objetivo PRE.
6. Ejecuta el despliegue de una rama protegida desde el workflow de `develop`. Valida acceso, expiración e invalidación, directo, capturas, grabación, reproducción, eventos, apagado y rollback. Conserva los dos digests de la combinación aprobada.

## Cámara y permisos de red

Configura las URLs en el host, por ejemplo:

```json
{
  "poco-x3": { "url": "http://IP_TAILSCALE_DEL_POCO:8080/video", "controls": true }
}
```

Como alternativa, `VIGIA_CAMERA_URL` crea la fuente `poco-x3`. Registra la fuente en **Cámaras** y actívala. Vigía restringe las conexiones a fuentes configuradas en Debian y mantiene una conexión MJPEG por fuente activa. Usa una fuente de pruebas en PRE cuando el Poco esté asignado a PRO.

Aplica reglas de Tailscale a las identidades reales de tu tailnet. La identidad de Debian debe poder contactar únicamente el TCP 8080 del teléfono para esta integración. Las identidades autorizadas para Vigía deben poder contactar el TCP 10443 o 10444 de Debian según entorno. Los runners CI necesitan acceso a la API de App Administration y al puerto de smoke correspondiente. Comprueba desde Debian y desde el contenedor que se obtiene HTTP 200 y un `Content-Type: multipart/x-mixed-replace` al abrir `/video`. Termina la sonda antes de activar la cámara. Usa una red Docker con salida para el backend y conserva PostgreSQL en la red interna.

## Promoción y restauración

Repite el aprovisionamiento para `pro` con contraseñas, archivos y datos independientes. Configura `surveillance:surveillance-pro` en `PRO_APPS` para el inicio con platform-up. El despliegue automático de PRO requiere que los checks de PRE pasen y que un revisor apruebe `production`. Conserva los digests previos para la recuperación desde App Administration.

El backup estándar del host incluye el dump PostgreSQL y el directorio de vídeo de PRO. Para una restauración consistente, detén la escritura de grabaciones durante la copia coordinada. En PRE, comprueba por separado la restauración del dump, la presencia de los MP4 y una reproducción por rango. La retención puede hacer que una grabación deje de estar disponible durante una consulta. Los horarios de grabación se expresan en UTC.
