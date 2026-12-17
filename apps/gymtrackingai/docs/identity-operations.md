# Operación de identidad (0.2.0)

La aplicación completa no está terminada. No activar PRE/PRO para uso real hasta
validar HTTPS, copias externas, recuperación y aceptación en destino.
Registro cerrado e IA desactivada por defecto. No hay endpoint HTTP de bootstrap.

## Primer administrador

Con PostgreSQL iniciado y la imagen API 0.2.0 construida, desde la raíz de app-hub:

```sh
docker compose -f apps/gymtrackingai/compose.dev.yaml run --rm --no-deps -it app \
  --spring.main.web-application-type=none --gym.bootstrap=true
```

Solicita email y contraseña (mínimo 12 caracteres, entrada oculta). La operación
usa una transacción con bloqueo y solo funciona una vez, con tabla de usuarios
vacía. Crea una cuenta verificada con roles USER y ADMIN. No pone credenciales en
argumentos de proceso ni las genera en logs. Iniciar/reiniciar después el servicio
API normal y acceder a `/` → `/cuenta` → `/administracion`.

En ejecución sin terminal, proporcionar archivos privados mediante
BOOTSTRAP_EMAIL_FILE y BOOTSTRAP_PASSWORD_FILE montados de solo lectura y legibles
por UID 10001. Mantener permisos restrictivos y retirarlos tras la operación.
No introducir el contenido en argumentos, historial o archivos versionados.

Para recuperar una cuenta ADMIN ya verificada desde el servidor, usar el mismo
comando sustituyendo `--gym.bootstrap=true` por `--gym.recover-admin=true`.
Solicita la cuenta y una nueva contraseña, reactiva la cuenta y revoca sus sesiones.
No convierte una cuenta USER en ADMIN ni recupera cuentas pendientes de borrado.
No existe una contraseña maestra. Usar control de acceso y auditoría del servidor.

## Correo y enlaces

Dev usa Mailpit en http://localhost:18025, puerto SMTP interno 1025, sin TLS ni
credenciales. La clave de cifrado pública de compose.dev.yaml es exclusivamente
para este entorno local. Los enlaces usan http://localhost:13000, independiente
de Host o cabeceras enviadas por clientes. El registro se abre explícitamente
por un ADMIN reautenticado, desde la administración.

PRE/PRO exige APP_PUBLIC_URL como origen HTTPS sin ruta. Configurar SMTP_HOST,
SMTP_PORT, SMTP_USERNAME, SMTP_FROM, SMTP_AUTH y SMTP_STARTTLS; mantener TLS y
validación del certificado. Preparar archivos db_password, smtp_password y
outbox_encryption_key bajo `/srv/secrets/<env>/gymtrackingai/`, grupo SECRETS_GID,
modo 0640 y directorios 0750, legibles por el UID correspondiente sin acceso público.
La clave outbox debe contener 32 bytes aleatorios codificados en base64, generados
con un gestor de secretos o `openssl rand -base64 32` y guardados en el archivo
privado, nunca en Git. No reutilizar claves entre PRE/PRO.

Si SMTP está deshabilitado, los archivos de correo pueden estar vacíos y el
registro permanece cerrado; las operaciones que necesitan correo devuelven 503.
El indicador de configuración no prueba entrega: verificar credenciales, TLS y
recepción con el proveedor antes de abrir registro.

La outbox cifra destinatario, asunto y cuerpo con AES-GCM. Verificación caduca en
24 horas y recuperación en 30 minutos; los tokens se almacenan como hash, tienen
un solo uso y viajan en fragmento URL, retirado por la SPA. No aparecen en la
petición HTTP inicial. SMTP se ejecuta después de guardar la operación, con lease,
timeouts y máximo tres intentos. El proveedor puede entregar duplicados tras un
fallo entre envío y confirmación; los enlaces conservan su condición de un solo uso.

Conservar la clave outbox en custodia separada de la copia y con acceso restringido. No rotarla
mientras haya mensajes pendientes cifrados con ella; esta versión no implementa
un keyring para descifrado con varias claves.

## Sesiones, administración y límites

Cookies HttpOnly, SameSite=Lax, Secure obligatorio fuera de dev/test. Duración
inactiva de 12 horas; acciones sensibles requieren reautenticación de menos de
cinco minutos. La contraseña nueva, suspensión y recuperación revocan sesiones.
La lista de sesiones muestra identificadores hash, nunca cookies. Al suspender
una cuenta se cancelan sus trabajos y notificaciones pendientes.

Cambios de roles/suspensión/borrado bloquean el singleton de instalación y
conservan al menos un ADMIN activo incluso bajo peticiones concurrentes. Auditoría
solo de metadatos: actor, acción, objetivo, resultado y requestId; ADMIN no accede
a futuros historiales privados de entrenamiento.

Límites persistentes en PostgreSQL: login por IP/cuenta, registro, recuperación,
verificación/reset, reautenticación y emisión CSRF. No se confía en
X-Forwarded-For de clientes. Tras un proxy compartido el límite IP es compartido;
configurar un esquema de proxies de confianza antes de cambiar esta política.

Solicitud de borrado: invalida sesiones y pone la cuenta en DELETION_PENDING;
la purga y las supresiones de restore pertenecen a la fase 8 y siguen pendientes.
No presentar este endpoint como borrado definitivo.

## Verificación y ramas

`./mvnw -B verify` requiere Docker: PostgreSQL y Mailpit son contenedores efímeros
sin relay externo. Incluye pruebas HTTP nativas y el JAR no web real. `npm run check`
verifica tipos, contrato, lint, Vitest y build. Playwright está aplazado por el
propietario; no hay aceptación E2E actual de estos flujos.

En los repos nuevos: main y develop parten del commit inicial; las ramas de
trabajo descienden de develop y las PR apuntan a develop. La base está en
feat/gymtrackingai-foundation; identidad continúa en feat/identity-administration.
No fusionar, publicar ni desplegar automáticamente.

## Aceptación local por navegador

En un Compose de desarrollo aislado y recién creado, usa el bootstrap anterior
con el correo reservado `operator@test.invalid`. Mantén el registro cerrado al
inicio. Desde la SPA, con Chromium instalado por Playwright o configurado en
`PLAYWRIGHT_CHROMIUM_PATH`, ejecuta en Bash:

```bash
read -rs -p 'Contraseña de ADMIN local: ' GYM_TEST_ADMIN_PASSWORD
export GYM_TEST_ADMIN_PASSWORD
E2E_BASE_URL=http://localhost:13000 npm run test:e2e -- --workers=1
unset GYM_TEST_ADMIN_PASSWORD
```

La prueba de identidad abre el registro durante el alta y lo vuelve a cerrar.
Usa Mailpit de Compose en 127.0.0.1:18025, crea usuarios de prueba y conserva
sus datos en la BD de desarrollo. No ejecutar sobre datos compartidos.
Ejecutar en serie evita cambios simultáneos de registro entre navegadores.
Las ejecuciones repetidas están sujetas a los límites de registro y acceso.
Sin la variable de contraseña se omite el recorrido autenticado.
