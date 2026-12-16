# Sincronización del catálogo en Debian

GitHub Actions ejecuta `validate.yaml` tras un push a develop. Cada dos minutos el host consulta origin y comprueba mediante la API pública de GitHub que la ejecución de push para ese SHA terminó con éxito. Avanza el checkout por fast-forward y llama a `POST /v1/catalog/reload` por la red Docker plat. El servidor guarda el último SHA aplicado en /var/lib/platform-catalog/applied después de recibir HTTP 200.

## Instalación única

El servicio actualiza **todo el checkout** montado por el executor, incluidos Compose y los ficheros de plataforma. Protege develop con revisiones obligatorias y limita quién puede modificar los workflows. Actívalo solo si esa rama es la fuente autorizada de configuración del host. El servicio no ejecuta docker compose up, despliega imágenes ni crea credenciales.

Usa un clon limpio de xabierscs-developer/app-hub en /srv/platform, en develop, con origin HTTPS público, propiedad de root y sin permisos de escritura para otros usuarios. Requiere Python 3, Git, Docker, certificados CA y acceso saliente a GitHub. Comprueba que APPHUB_HOST_PATH del executor corresponde a esa ruta. Conserva los archivos .env reales fuera del control de versiones.

Desde el checkout revisado, con App Administration en ejecución, instala las unidades. Repite la instalación tras cambiar el script o las unidades.

```bash
sudo install -Dm644 platform/host/catalog_sync.py /usr/local/lib/platform/catalog_sync.py
sudo install -m644 platform/host/systemd/platform-catalog.{service,timer} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl start platform-catalog.service
sudo journalctl -u platform-catalog.service -n 20 --no-pager
sudo systemctl enable --now platform-catalog.timer
```

Si usas rutas distintas, configura /etc/platform/catalog.env antes de arrancar. Estos son los valores predeterminados.

```ini
PLATFORM_ROOT=/srv/platform
CATALOG_BRANCH=develop
PLAT_NETWORK=plat
EXECUTOR_TOKEN_FILE=/srv/secrets/pro/appadministration/executor_token
```

La rama debe tener validación de push habilitada. El token se lee del fichero local. No lo copies al repositorio ni a GitHub Actions. El executor debe pertenecer al proyecto Compose appadministration, servicio executor, accesible desde el host por IPv4 en el puente plat.

## Comprobar y recuperar

- Verifica `systemctl list-timers platform-catalog.timer`, el SHA de `git rev-parse HEAD` y el diario. Tras una recarga, espera hasta 30 s por la caché y consulta GET /v1/catalog desde App Administration. Comprueba ambos entornos aunque sus contenedores aún no existan.
- Una validación pendiente, fallida o ausente deja el checkout intacto. Si hay divergencia o cambios locales, revísalos y concilia el clon con la rama protegida. Los errores de red se reintentan en el siguiente ciclo.
- Si la recarga falla después de actualizar Git, los ficheros quedan en la nueva revisión. El executor conserva el catálogo anterior si rechaza el nuevo. Evita releases hasta resolver la incidencia. Comprueba la red, el secreto y los logs del executor. Corrige el catálogo con una PR o revierte el cambio en GitHub. El timer vuelve a intentarlo sin necesidad de otro commit si se recupera la conexión.
- Para pausar, ejecuta `sudo systemctl disable --now platform-catalog.timer` y espera a que termine el servicio en curso. Para forzar otra lectura del mismo SHA tras una reparación, mueve el fichero applied a una copia de respaldo y arranca el servicio.
