# app-hub

Infraestructura y contratos API de los proyectos del servidor Debian.

## Librería Punto Aparte

El código vive en el repositorio `libreria-punto-aparte`, situado junto a `app-hub`. Su Dockerfile construye el frontend React dentro del backend Java 21. Compose ejecuta la aplicación y MySQL 8.4 con volúmenes independientes por entorno. El contrato se encuentra en `apps/libreria-punto-aparte/openapi.yaml`.

Desde `apps/libreria-punto-aparte`, copia `.env.pro.example` a `.env.pro` y `.env.pre.example` a `.env.pre`. Configura contraseñas distintas y aleatorias para cada entorno. Añade el dominio de Tailscale a `PAPELERIA_ALLOWED_HOSTS` cuando lo conozcas.

```sh
docker compose --env-file .env.pro up -d --build --wait
docker compose --env-file .env.pre -f compose.yaml -f compose.pre.yaml up -d --build --wait
docker compose --env-file .env.pre -f compose.yaml -f compose.pre.yaml stop
```

PRO escucha en `127.0.0.1:8081`, PRE en `127.0.0.1:8082`. Configura Tailscale Serve en Debian para acceder mediante HTTPS. La aplicación conserva su modelo de acceso a través de la red privada y PIN para operaciones sensibles. El puerto MySQL se mantiene en la red de Compose.

`stop` conserva los datos y PRE permanece detenido tras reiniciar el servidor. PRO se reinicia automáticamente. Los nombres de proyecto `libreria-pre` y `libreria-pro` aíslan sus redes y volúmenes.

Las copias de la aplicación usan `mysqldump` y se descargan como SQL. Para activar las copias programadas, configura `/backups` en Ajustes. Conserva una copia adicional fuera del servidor y verifica la restauración en PRE.

Las bases SQLite existentes requieren una importación de datos a MySQL antes del cambio de producción. Conserva el fichero original y ensaya la importación en PRE.
