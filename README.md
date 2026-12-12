# app-hub

Infraestructura y contratos API de los proyectos del servidor Debian.

## Librería Punto Aparte

El backend Java 21 vive en `libreria-punto-aparte` y la SPA React en `spa-libreriapuntoaparte`. Sitúa los dos repositorios junto a `app-hub`. Compose construye un contenedor para el backend, otro para la SPA con Nginx y un tercero para MySQL 8.4. Nginx sirve la interfaz y reenvía `/api/` al backend, conservando el host, las cookies y las descargas. Los volúmenes de datos son independientes por entorno. El contrato se encuentra en `apps/libreria-punto-aparte/openapi.yaml`.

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

## Contrato de Librería compartido

`apps/libreria-punto-aparte/openapi.yaml` es la fuente de los endpoints de Librería. El backend usa OpenAPI Generator para generar las interfaces Spring e implementarlas en sus controladores. La SPA genera el cliente TypeScript Fetch y los modelos y los importa desde `src/generated/app-hub`.

Los dos proyectos fijan la misma revisión de app-hub. El backend la declara en `backend/pom.xml` y la SPA en `api-contract.json`. Las construcciones descargan esa revisión del contrato. Para cambiar la API, actualiza el contrato aquí y después la revisión en ambos consumidores. Las compilaciones y las pruebas detectan diferencias de rutas, parámetros y llamadas.

`LIBRERIA_SOURCE` y `LIBRERIA_SPA_SOURCE` permiten elegir las carpetas de los checkouts. `LIBRERIA_IMAGE` y `LIBRERIA_SPA_IMAGE` permiten elegir las imágenes. El puerto público del entorno pertenece a la SPA. El backend y MySQL quedan dentro de la red de Compose.
