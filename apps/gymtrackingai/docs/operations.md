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

Para el edge privado instala solo el sitio y el puerto del entorno autorizado.
Copia su plantilla de caddy a platform/edge/sites con extensión .caddy y
traslada su entrada de edge.override.yaml al Compose administrado. Valida las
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

## Inventario del 17 de diciembre de 2026

Debian 13.8, i5-8300H con 8 CPU lógicas, 15 GiB de RAM y 11 GiB disponibles
en la muestra. pre.slice aplica una cuota compartida de 1,5 CPU y 4 GiB. Quedaban 92 GiB libres en raíz y 869 GiB en el HDD.
Docker 29.10.2 y Compose 5.8.1. El edge actual escucha en la IP de Tailscale
en 443, 3443, 8443/8444 y 9443/9444. 10443/10444 estaban libres en la muestra.
Prometheus y Alertmanager responden en loopback. Los timers de backup y
simulacro estaban activos y systemd reportó éxito para ambos servicios.
El montaje local de copias es /dev/sdb1; su éxito no acredita la existencia
de una réplica remota. El usuario SSH no puede leer el socket Docker ni usar
sudo sin contraseña.

Verificaciones de operador en el host, de solo lectura y sin volcar entornos:

~~~bash
sudo docker ps --format 'table {{.Names}}	{{.Status}}	{{.Ports}}'
sudo docker network ls
sudo docker volume ls
sudo docker stats --no-stream
sudo docker exec edge-caddy-1 caddy validate --config /etc/caddy/Caddyfile
sudo nft list ruleset
sudo systemctl show platform-backup.service platform-restore-test.service -p Result -p ExecMainStatus
sudo awk -F= '/^[[:space:]]*RESTIC_REPOSITORY_REMOTE=/{print "Revisar destino remoto en configuración privada"}' /etc/platform/restic.env
sudo git -C /srv/platform rev-parse --short HEAD
~~~

El Compose limita PRE a 864 MiB y 2 CPU, y PRO a 1376 MiB y 3 CPU.
Son límites configurados. Obtener consumos con docker stats durante PRE.
Para tailscale, confirmar con cada perfil autorizado que el sitio es accesible y
que PostgreSQL, Mailpit y Actuator quedan fuera del edge. PRE propuesto
https://debian-pc.tailb13047.ts.net:10444 y PRO :10443. Publicar nuevos puertos
en el Caddy existente puede recrear el contenedor e interrumpir brevemente
los otros sitios. Programar esa intervención con autorización. Integrar los nuevos puertos en la
configuración administrada que carga platform-up al arrancar. Un override
aplicado manualmente no persiste frente a un arranque con Compose base.

## Primera instalación autorizada

Con el catálogo aprobado instalado en /srv/platform y ambos digest firmados
verificados, ejecutar en una consola de administración. Ejemplo PRE:

~~~bash
stage=pre
app=/srv/platform/apps/gymtrackingai
secret=/srv/secrets/$stage/gymtrackingai
sudo install -d -o 70 -g 70 -m 0700 /srv/data/$stage/gymtrackingai/postgres
sudo install -d -o root -g 20000 -m 0750 "$secret"
# Una sola vez y antes de arrancar la BD. Los archivos existentes se conservan.
sudo bash -s -- "$secret" <<'BOOTSTRAP'
set -eu
set -o noclobber
umask 077
cd "$1"
[[ -e db_password ]] || openssl rand -hex 32 > db_password
[[ -e outbox_encryption_key ]] || openssl rand -base64 32 > outbox_encryption_key
for key in openai_api_key deepseek_api_key; do
  [[ -e "$key" ]] || : > "$key"
done
chown root:20000 db_password outbox_encryption_key openai_api_key deepseek_api_key
chmod 0640 db_password outbox_encryption_key openai_api_key deepseek_api_key
BOOTSTRAP
sudo test -e "$app/.env.pre" || sudo install -o root -g 10002 -m 0640 "$app/.env.pre.example" "$app/.env.pre"
sudoedit "$app/.env.pre"
# Guardar smtp_password mediante el gestor del operador, root:20000 modo 0640.
sudo python3 "$app/scripts/update.py" pre "$app/.env.pre"
compose=(sudo docker compose --env-file "$app/.env.pre" -f "$app/compose.yaml" -f "$app/compose.pre.yaml")
"${compose[@]}" pull
"${compose[@]}" up -d --wait --no-build
"${compose[@]}" run --rm --no-deps -it app --spring.main.web-application-type=none --gym.bootstrap=true
~~~

Instalar la plantilla .env solo si todavía no existe. Usar root:10002 y modo
0640 para que el executor de AppAdministration pueda leerla, igual que Finance.
Mantener las credenciales en archivos separados. Rellenar los dos digest,
APP_PUBLIC_URL, usuario y remitente SMTP con la configuración aprobada.
Para actualizaciones, el catálogo reconoce ambos repositorios. El script
scripts/deploy.sh realiza actualizaciones por componente. Para una pareja que
requiera cambiar ambos componentes a la vez, aplicar los dos digest en una
operación Compose con update.py, tras copia y revisión de compatibilidad.
La publicación desde Actions requiere referencias protegidas. La promoción
PRE requiere autorización explícita y PRO una segunda autorización tras PRE.

## Automatización de copias en el host

Usar montajes externos distintos para copia y bajas. Preferir un NAS o segundo
host existente con control de acceso independiente. Otra opción es almacenamiento
de objetos con cifrado, inmutabilidad y ciclo de vida mediante un cliente
compatible, sujeto a aprobación y cotización de capacidad y transferencia.
Los timers incluidos esperan sistemas de archivos montados con soporte de
enlaces duros. Validar restauración y alertas antes de habilitar los timers PRO.

En /etc/platform/gymtrackingai-pre-recovery.env (root:root 0600), configurar
BACKUP_MOUNT, SUPPRESSIONS_MOUNT y BACKUP_ENCRYPTION_RECIPIENT. Importar solo
la clave pública en el llavero root. Custodiar fuera del host la clave privada
y, por separado, la clave de la outbox. El PostgreSQL de GymTrackingAI se
excluye del pg_dumpall genérico para preservar la exclusión de datos efímeros.

~~~bash
units=/srv/platform/apps/gymtrackingai/docs/systemd
sudo install -m 0644 "$units"/gymtrackingai-* /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl start gymtrackingai-backup@pre.service gymtrackingai-suppressions@pre.service
sudo systemctl show -p Result -p ExecMainStatus gymtrackingai-backup@pre.service gymtrackingai-suppressions@pre.service
sudo systemctl enable --now gymtrackingai-backup@pre.timer gymtrackingai-suppressions@pre.timer
~~~

El script escribe métricas para node-exporter en /srv/data/platform/textfile.
Instalar y validar [las reglas de ejemplo](gymtrackingai-alerts.example.yml) en
Prometheus. Comprobar la presencia de ambas métricas para cada entorno activo y
simular un fallo para confirmar la entrega en Alertmanager. Verificar los checksum y autenticidad
del almacenamiento en el host de recuperación. La suma lateral detecta daños
accidentales. Para supresiones, el checkpoint por minuto es una salvaguarda
operativa. La réplica duradera por evento y su reconciliación siguen pendientes.
No abrir un servicio restaurado cuyo registro de bajas tenga cobertura incierta.

## Activación de la entrega continua

Proteger develop, main y los tags de versión en ambos repositorios antes de
publicar imágenes. Configurar GYMTRACKINGAI_PUBLISH=true solo al autorizar
la publicación desde referencias protegidas. Configurar los environments pre y production con revisores
obligatorios, límites de referencias, ADMIN_API_URL y SMOKE_URL para cada etapa,
los secretos OAuth de Tailscale y un token limitado a gymtrackingai:pre o
gymtrackingai:pro. Activar GYMTRACKINGAI_DEPLOY_PRE=true solo después de autorizar
el uso de Actions para PRE. Activar GYMTRACKINGAI_DEPLOY_PRO=true por separado
después de aceptar PRE y autorizar PRO. El segundo job exige que PRE haya pasado.
Los dos jobs consumen el mismo digest del componente. Para cambios que requieran
MIC y SPA simultáneamente, aplicar la pareja de digest aprobada con update.py
durante la ventana de mantenimiento y validar con smoke.py.
