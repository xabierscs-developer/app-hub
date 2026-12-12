# app-hub

Infraestructura y contratos API de los proyectos del servidor Debian.

## Administración de aplicaciones

El contrato compartido está en `platform/openapi.yaml`. `mic-appadministration`
implementa esta API con Java 21 y Spring Boot y `spa-appadministration` la consume
con React para mostrar PRE y PRO.
La primera aplicación administrable es `libreria-punto-aparte`.

Cada acción se dirige a una aplicación y un entorno. `start` arranca el conjunto,
`stop` detiene la aplicación, `restart` reinicia la aplicación y `shutdown` detiene
aplicación y MySQL. Las operaciones conservan los volúmenes y permiten consultar
su resultado mediante el identificador devuelto y la cabecera `Location`.

El servicio resolverá los despliegues desde un catálogo configurado. Para esta
aplicación utilizará `libreria-pre` con `.env.pre`, `compose.yaml` y
`compose.pre.yaml`, y `libreria-pro` con `.env.pro` y `compose.yaml`.
La ruta base de la API es `/api/administration/v1`.

`POST /session` abre una sesión de administración y devuelve el token CSRF.
`GET /session` recupera el token y `DELETE /session` cierra la sesión. Las acciones
requieren una clave de idempotencia y permiten consultar la operación activa
de cada despliegue. Los README de ambos repositorios contienen el arranque local
y la configuración HTTPS para el servidor.

## Librería Punto Aparte

El código vive en el repositorio `libreria-punto-aparte`, situado junto a `app-hub`. Su Dockerfile construye el frontend React dentro del backend Java 21. Compose ejecuta la aplicación y MySQL 8.4 con volúmenes independientes por entorno. El contrato se encuentra en `apps/libreria-punto-aparte/openapi.yaml`.

Desde `apps/libreria-punto-aparte`, copia `.env.pro.example` a `.env.pro` y `.env.pre.example` a `.env.pre`. Configura contraseñas distintas y aleatorias para cada entorno. Añade el dominio de Tailscale a `PAPELERIA_ALLOWED_HOSTS` cuando lo conozcas.

```sh
docker compose --env-file .env.pro up -d --build --wait
docker compose --env-file .env.pre -f compose.yaml -f compose.pre.yaml up -d --build --wait
docker compose --env-file .env.pre -f compose.yaml -f compose.pre.yaml stop
```

PRO escucha en `127.0.0.1:8081`, PRE en `127.0.0.1:8082`. Configura Tailscale Serve en Debian para acceder mediante HTTPS. Al abrir la aplicación se solicita el nombre del operario. Se recuerda en el navegador y puede cambiarse desde el menú lateral. Los nombres se guardan en la tabla users y se utilizan en los movimientos y la auditoría. El acceso sigue pasando por la red privada. El puerto MySQL se mantiene en la red de Compose.

`stop` conserva los datos y PRE permanece detenido tras reiniciar el servidor. PRO se reinicia automáticamente. Los nombres de proyecto `libreria-pre` y `libreria-pro` aíslan sus redes y volúmenes.

Las copias de la aplicación usan `mysqldump` y se descargan como SQL. Para activar las copias programadas, configura `/backups` en Ajustes. Conserva una copia adicional fuera del servidor y verifica la restauración en PRE.

Las bases SQLite existentes requieren una importación de datos a MySQL antes del cambio de producción. Conserva el fichero original y ensaya la importación en PRE.
