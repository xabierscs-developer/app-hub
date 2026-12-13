# Restauracion de finance

Aplica a MySQL de `finance` (PRO o PRE). Ver tambien `recuperacion-ante-desastres.md`.

1. Para la API para que no escriba durante la carga (el contenedor `mysql` sigue en marcha):
   `docker compose -p finance-pro -f /srv/platform/apps/finance/compose.yaml stop app spa`
2. Localiza el volcado: `restic -r /srv/backups/restic snapshots --tag pro` y restauralo a un directorio temporal
   (`restic restore latest --tag pro --target /tmp/r --include '*mysql-finance-pro-mysql-1.sql.gz'`).
3. Carga el volcado (usa `db_root_password` dentro del contenedor):
   `platform/backup/restore.sh` (pide confirmacion para PRO) o, a mano:
   `gunzip -c <volcado>.sql.gz | docker exec -i finance-pro-mysql-1 sh -c 'MYSQL_PWD="$(cat /run/secrets/db_root_password)" exec mysql -uroot'`
4. Arranca: `docker compose -p finance-pro -f /srv/platform/apps/finance/compose.yaml start app spa` y espera `healthy`.
5. Verifica: `https://finance.<INTERNAL_DOMAIN>/healthz` y un login de prueba; revisa que el esquema coincide con la version de la API desplegada
   (si restauras un volcado antiguo con una imagen mas nueva, Flyway migrara al arrancar; con una imagen mas antigua, usa el rollback de imagen primero).
6. Prueba periodica: `platform-restore-test` ya incluye todo `platform.backup=mysql`.