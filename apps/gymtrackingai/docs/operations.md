# Operación de PRE y PRO

## Preparación

Trabaja desde apps/gymtrackingai. Mantén separados datos, secretos, nombres
de cookie y credenciales de ambos entornos. Revisa los permisos y directorios
del [README](../README.md). Usa las imágenes verificadas de cada PR por
digest, los archivos .env.pre.example y .env.pro.example como plantillas y
una red edge administrada. No publiques los puertos de la SPA, MIC ni
PostgreSQL. La base está en la red interna back.

En SECRETS_DIR/ENV/gymtrackingai prepara cinco archivos root con el grupo
SECRETS_GID y modo 0640. Usa db_password aleatoria de al menos 20 caracteres,
outbox_encryption_key en base64 de 32 bytes, smtp_password y, vacíos hasta
la autorización de cada proveedor, openai_api_key y deepseek_api_key.
El MIC lee estos montajes mediante configtree. Al rotarlos recrea el proceso.
Coordina los cambios de contraseña con PostgreSQL. Mantén en custodia
separada las claves necesarias para descifrar el correo pendiente y las copias.

## HTTPS y comprobaciones

Para el edge privado copia los ejemplos de caddy a platform/edge/sites
con extensión .caddy. Integra edge.override.yaml, valida los puertos y las
ACL de tailnet e instala un certificado válido para TS_HOSTNAME mediante
tls_tailnet. APP_PUBLIC_URL debe coincidir con el origen exacto del navegador,
incluido el puerto 10444 en PRE o 10443 en PRO. Comprueba antes que la IP de
bind existe dentro del contenedor de Caddy. Valida la configuración con
caddy validate en la imagen del edge antes de recargar. HSTS incluye
subdominios. Revisa su alcance. No registres URI ni tokens.

~~~sh
python3 scripts/update.py pre /privado/gym.pre.env
python3 scripts/verify-contracts.py
~~~

El primer comando solo revisa la configuración resuelta. No confirma la
existencia de imágenes ni prueba las credenciales. Para la primera instalación
autorizada, usa docker compose con el mismo archivo de entorno, compose.yaml y,
en PRE, compose.pre.yaml. Descarga imágenes y arranca con up -d --wait.
Crea el primer ADMIN según [identidad](identity-operations.md). Ejecuta antes
de abrir el registro y con certificado confiable el siguiente control.

~~~sh
python3 scripts/smoke.py "https://$TS_HOSTNAME:10444"
~~~

Para actualizar, verifica la copia mediante un simulacro, registra los
digest actuales, detén escrituras, comprueba migraciones y ventana de
mantenimiento. Solo con autorización ejecuta los comandos de cambio.

~~~sh
python3 scripts/update.py pre /privado/gym.pre.env --apply --backup "$BACKUP"
python3 scripts/smoke.py "https://$TS_HOSTNAME:10444" --existing
~~~

Repite en PRO únicamente tras aceptación de PRE. Comprueba salud, acceso,
correo y persistencia tras reinicio. Si falla, aísla el tráfico. Usa los
digest anteriores solo si el esquema es compatible. En otro caso recupera
en una base aislada, concilia los cambios y las bajas y valida antes de
redirigir tráfico. Configura límites de logs de 14 días en la plataforma.
La rotación por tamaño del Compose no garantiza esa antigüedad.

## Copias y recuperación

Configura PG_CONTAINER con el identificador de PostgreSQL, PGUSER y
PGDATABASE con gymtrackingai. El script usa docker exec por socket local.
Importa únicamente la clave pública verificada de recuperación y exporta
BACKUP_ENCRYPTION_RECIPIENT con su huella GPG completa de 40 caracteres.
Conserva la privada fuera del servidor. Emplea un destino externo montado
con permisos restringidos y soporte de enlaces duros. Verifica el montaje,
la firma o integridad autenticada del almacenamiento y la frescura de cada
archivo. El cifrado por sí solo no acredita el origen.

~~~sh
stamp=$(date -u +%Y%m%dT%H%M%SZ)
scripts/recovery.sh backup "$BACKUP_DESTINATION/db-$stamp.gpg"
scripts/recovery.sh registry "$BACKUP_DESTINATION/bajas-$stamp.gpg"
~~~

Automatiza la copia diaria antes de agotar 24 horas y alerta por antigüedad
o error. Retén 30 días. Replica las bajas independientemente al producirse
cada solicitud. El comando registry también sirve para exportar el estado
más reciente al congelar escrituras. Nunca des por vigente el registro
incluido en una copia anterior. Comprueba la cobertura hasta el incidente.

Para el simulacro usa PostgreSQL 17 vacío sin red ni MIC, con el mismo
rol y una base cuyo nombre empiece por gym_restore_. Carga la clave privada
solo en el host aislado y desbloquéala con gpg-agent. Verifica la procedencia
de ambos archivos antes de restaurar. Una copia SQL no confiable es peligrosa.

~~~sh
export PG_CONTAINER="$CONTENEDOR_AISLADO" PGDATABASE=gym_restore_prueba
export ISOLATED_TARGET="$PG_CONTAINER/$PGDATABASE"
scripts/recovery.sh restore "$BACKUP" "$ULTIMAS_BAJAS"
~~~

La restauración aplica las supresiones y revoca sesiones antes del arranque.
Ante un fallo descarta el destino aislado y repite en otro vacío. Sigue
[privacidad](privacy.md) para comprobar las bajas, ADMIN, cola de correo,
reservas y trabajos. Verifica datos de control y acceso con el envío externo
bloqueado. Mide el RPO desde la última copia consistente y el RTO desde el
incidente hasta la validación del servicio. Los objetivos son 24 h y 4 h.

## Ensayo reproducible sin despliegue

Con tres repositorios hermanos, Java 21 en PATH, Docker, GnuPG, Python 3,
OpenSSL, Node 24 y Chromium, ejecuta primero Maven Wrapper verify en el MIC y
npm ci y npm run check en la SPA. El ensayo utiliza el classpath de pruebas
generado por Surefire y el bundle de producción de la SPA. Reserva los puertos
locales 11025, 18025, 18088 y 13000. El siguiente ejemplo usa Chromium instalado
en Linux. No se requieren credenciales reales.

~~~sh
python3 scripts/check-release.py
PLAYWRIGHT_CHROMIUM_PATH=/usr/bin/chromium scripts/acceptance.sh
~~~

El proceso crea PostgreSQL y Mailpit efímeros y arranca el servidor de pruebas
en loopback con un adaptador HTTP local. Se excluyen las claves del entorno.
El operador y el usuario de prueba desaparecen con los contenedores. El
registro de supresiones simula una baja posterior a la copia. La verificación
de recuperación usa un segundo PostgreSQL sin red y no sirve tráfico.
El reloj del ensayo usa el día UTC actual. Evita cruzar la medianoche UTC.

Una referencia inicial para el servidor son 2 vCPU y 4 GB de RAM. Dimensiona
almacenamiento, memoria y coste de copias tras medir el volumen propio. El
presupuesto de IA no incluye el coste del servidor, almacenamiento ni SMTP.
