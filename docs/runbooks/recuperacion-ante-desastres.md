# Recuperacion ante desastres

Antes de nada: ten a mano (fuera del servidor) la clave age, `restic_password`, token de Tailscale/Cloudflare y el repo `app-hub-secrets`. Sin clave age y sin password de restic no hay recuperacion.

| Escenario | Ruta |
|---|---|
| Un contenedor/BD danado | A. Restaurar BD |
| Disco de datos muerto / host perdido | B. Reconstruccion completa |
| Backup local inutilizable | C. Restaurar desde remoto |
| Secretos comprometidos | `rotacion-de-secretos.md` |

## A. Restaurar una BD de PRO
```bash
sudo /srv/platform/platform/backup/restore.sh --list
sudo /srv/platform/platform/backup/restore.sh --snapshot latest --target /srv/backups/restore-manual
ls /srv/backups/restore-manual/srv/backups/staging/*/      # volcados *.sql.gz
# Para las apps que usan la BD y carga el volcado:
docker compose -p libreria-pro -f /srv/platform/apps/libreria-punto-aparte/compose.yaml stop app
sudo /srv/platform/platform/backup/restore.sh --load-db <contenedor-mysql> --dump <fichero.sql.gz> --confirm
docker compose -p libreria-pro -f /srv/platform/apps/libreria-punto-aparte/compose.yaml start app
```
Verifica: healthcheck de la app y consulta de negocio. Si dudas, restaura antes en PRE (`--load-db` sobre una BD PRE).

## B. Reconstruccion completa
1. Instala Debian y sigue `instalacion-desde-cero.md` hasta el paso 3 (bootstrap + Tailscale). Usa el mismo nombre de host Tailscale si puedes (o actualiza `TAILSCALE_IP` y DNS).
2. Restaura la clave age: `/root/.config/sops/age/keys.txt` (0600) y ejecuta `secrets-sync.sh`.
3. Restaura `/etc/platform/restic.env`; conecta el disco de backups en `/srv/backups` (o usa el remoto, C).
4. Restaura datos: `restore.sh --target /srv/backups/restore-dr`; copia `srv/data/pro` a `/srv/data/pro` conservando permisos (`rsync -a`) y `etc/platform` a `/etc/platform`.
5. `systemctl start platform` (crea los contenedores y volumenes vacios de BD).
6. Carga los volcados (A) con las apps paradas, arranca las apps.
7. Ejecuta un backup y un restore-test para validar el nuevo host.
Objetivo orientativo: RPO 24 h (backup diario), RTO 2-4 h.

## C. Desde el repo remoto
```bash
sudo /srv/platform/platform/backup/restore.sh --repo remote --snapshot latest --target /srv/backups/restore-dr
```
Requiere `RESTIC_REPOSITORY_REMOTE` y sus credenciales en `/etc/platform/restic.env`. Si el repo local esta corrupto: `restic -r /srv/backups/restic check --read-data`; si falla, reinicializa y deja que el siguiente backup lo rellene.

## Prueba periodica
`platform-restore-test.timer` ejecuta cada mes una restauracion en una red interna PRE y expone `restore_test_last_success_timestamp` (alerta si > 40 dias). Ademas, cada trimestre haz una restauracion completa B en una VM.
