# Registro Zot (opcional)

No es imprescindible: el flujo por defecto publica en **GHCR** y despliega por digest. Zot solo aporta
cache local y independencia de Internet (~50-128 MB RAM). Con `--profile registry` el contenedor no
arranca por defecto ni lo levanta `platform-up`.

Requisitos: `/srv/data/platform/zot` (uid 1000) y `/srv/secrets/platform/zot_htpasswd`
(`htpasswd -nbB usuario clave`, 0400, propietario 1000:1000). Publica con una ruta Caddy tailnet-only
(copia `platform/edge/sites/grafana.caddy` apuntando a `zot:5000`) y une el contenedor a `edge`.
