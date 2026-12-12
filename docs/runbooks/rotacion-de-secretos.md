# Rotacion de secretos

Principio: se rota en el repo `app-hub-secrets` (SOPS), se sincroniza con `secrets-sync.sh` y se recrean los contenedores afectados. Pro y PRE tienen valores distintos: rota cada entorno por separado.

## Calendario
| Secreto | Frecuencia | Impacto |
|---|---|---|
| Contrasenas de BD / admin de apps | 6-12 meses o ante sospecha | reinicio de la app |
| Token Cloudflare (DNS) | 12 meses | Caddy (renovaciones) |
| Token del tunnel | ante sospecha | cloudflared |
| `restic_password` | solo si se compromete | ver abajo |
| Clave age | ante perdida de un dispositivo | re-cifrar todo |
| Tokens de despliegue CI | 6 meses | GitHub Environments |
| Claves SSH admin | al cambiar de equipo | `authorized_keys` |

## Procedimiento general
```bash
# 1. portatil: edita y cifra
./platform/secrets/gen-secret.sh -n 32
sops pro/<app>/<secreto>.sops.yaml && git commit -am "rota <secreto>" && git push
# 2. servidor
cd /root/app-hub-secrets && git pull
sudo /srv/platform/platform/secrets/secrets-sync.sh --src /root/app-hub-secrets --env pro --app <app>
# 3. recrea el servicio (Compose no recarga secretos en caliente)
docker compose -p <proyecto> -f /srv/platform/apps/<app>/compose.yaml up -d --force-recreate <servicio>
```
Comprueba: healthcheck OK, login funciona, y el valor antiguo ya no sirve.

## Contrasenas de BD
La imagen MySQL/Postgres solo lee la contrasena inicial al crear el volumen: **cambiala tambien dentro de la BD**.
```bash
docker exec -it <mysql> sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "ALTER USER \"papeleria\"@\"%\" IDENTIFIED BY \"<nueva>\""'
```
Orden: 1) ALTER USER con la nueva, 2) actualiza secreto + sync, 3) recrea app y BD (si el root cambia, el backup usa el valor del entorno del contenedor), 4) lanza un backup.

## restic_password
`restic key add` (nueva clave) -> actualiza el fichero -> `restic key remove <id-antiguo>`. Para ambos repos (local y remoto). Guarda la nueva fuera de linea.

## Clave age
1. `age-keygen` nueva; anade su recipient en `.sops.yaml` y ejecuta `sops updatekeys` en todos los ficheros; quita la antigua; commit.
2. Instala la clave nueva en el servidor; `secrets-sync.sh` de nuevo.

## Compromiso confirmado
Rota TODO lo accesible por el componente afectado, revoca en origen (Cloudflare, GitHub, Tailscale), revisa logs (`journalctl`, Loki) y `docker ps` por contenedores ajenos, y anota el incidente.
