# Vigía

El catálogo contiene `surveillance:pre` y `surveillance:pro`. El contrato de
la primera fase documenta salud y sesiones. Ambos consumidores deben generar
desde la misma revisión de App Hub y registrar el SHA en su repositorio.

## Instalación en Debian

1. Comprueba los puertos de Caddy 10443 (PRO) y 10444 (PRE), y los puertos
   loopback 8203 y 8204, con `ss -ltn`. Mantén los listeners de Caddy
   publicados exclusivamente en la IP Tailscale del host.
2. Crea `/srv/data/{pre,pro}/surveillance/postgres` con propietario
   999:999 y modo 0750 para PostgreSQL 17 Bookworm. Crea los directorios
   `/srv/secrets/{pre,pro}/surveillance` con acceso restringido.
   Los ficheros `db_password` deben poder leerse desde los UID 999 y
   10001, y `password_hash` desde el UID 10001. Usa valores distintos por
   entorno. El fichero de autenticación contiene el hash PHC Argon2id.
3. Copia los ejemplos de entorno y configura ambos digests GHCR. Confirma la
   sincronización del catálogo, el estado del executor y las redes antes de
   aplicar Caddy. Añade PRO a `PRO_APPS` según la configuración del host.
4. En Tailscale autoriza a Debian a acceder al Poco por TCP 8080, y a los
   usuarios autorizados a acceder a los puertos de Vigía en Debian. Limita la
   identidad efímera de CI a la API de Administration y los smoke tests.
   Comprueba que el contenedor PRE puede alcanzar la cámara.
5. Instala el fichero de descubrimiento de Prometheus al activar PRO.
   Incluye PRE temporalmente para evitar alertas mientras está parado.
6. Valida PRE con las rutas `/healthz` y `/api/surveillance/v1/health`,
   acceso y cierre de sesión desde navegador, y rollback a los digests
   anteriores. Verifica logs, métricas y estado en App Administration.
   Comprueba el flujo de release antes de solicitar aprobación de PRO.

Las grabaciones y las credenciales de las cámaras deben permanecer en el
servidor. Usar una cámara simulada en las pruebas de CI permite ejecutar la
suite sin acceso al dispositivo de la tailnet.
