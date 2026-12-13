# Secretos: SOPS + age

Los secretos viven cifrados en un repo **privado** `app-hub-secrets` (nunca en app-hub). El servidor
los descifra a ficheros en `/srv/secrets/<env>/<app>/` (0400) que Compose monta como Docker secrets.

## Estructura del repo de secretos

```
.sops.yaml                          # copia de platform/secrets/.sops.yaml con tus claves publicas
pro/appadministration/admin_password.sops.yaml   # {admin_password: "..."} -> fichero admin_password
pro/libreria/db_password.sops.yaml               # id de catalogo (no la carpeta/repo): /srv/secrets/pro/libreria/
pro/libreria/.owner  pro/libreria/.mode          # opcionales: "999:10001" y "0440" (mysql 999 y la API 10001 leen ambos)
pro/appadministration/.owner  .mode              # "10001:10002" y "0440" (mic 10001 y executor 10002 leen executor_token)
pro/finance/{db_password,db_root_password,admin_password}.sops.yaml   # /srv/secrets/pro/finance/ (.owner 999:10001, .mode 0440; .owner.admin_password 10001:10001, .mode.admin_password 0400)
pre/...   platform/...                           # platform: grafana_admin_password, restic_password, ...
```

`.owner.<clave>` / `.mode.<clave>` (opcionales) fijan propietario y modo de UN fichero y tienen prioridad sobre `.owner`/`.mode`.
La carpeta especial `<env>/_/` escribe sus ficheros directamente en `/srv/secrets/<env>/` (para `platform`:
`/srv/secrets/platform/grafana_admin_password`, `alertmanager_webhook_secret`, ... con propietarios distintos:
`platform/_/.owner.grafana_admin_password` = `472:472`).
## Alta inicial

```bash
# 1. Claves age (una por servidor; guarda la privada ademas en un gestor OFFLINE)
age-keygen -o ~/.config/sops/age/keys.txt        # en tu portatil: clave de edicion
sudo install -d -m 0700 /root/.config/sops/age
age-keygen | sudo tee /root/.config/sops/age/keys.txt >/dev/null && sudo chmod 0600 /root/.config/sops/age/keys.txt
sudo grep 'public key' /root/.config/sops/age/keys.txt   # -> recipient del servidor

# 2. Crea/edita un secreto (se abre el editor, se cifra al guardar)
sops pro/appadministration/admin_password.sops.yaml

# 3. Genera valores fuertes
./gen-secret.sh -n 32               # alfanumerico
./gen-secret.sh -n 32 --hex --out /tmp/x

# 4. En el servidor
git clone git@github.com:<org>/app-hub-secrets.git /root/app-hub-secrets
sudo ./secrets-sync.sh --src /root/app-hub-secrets
```

`.owner` y `.mode` (opcionales, uno por carpeta `<env>/<app>`) fijan el propietario `uid:gid` y el modo octal de
TODOS sus ficheros (defecto `root:root 0400`).

`secrets-sync.sh` es idempotente: reescribe de forma atomica y **borra** los ficheros que ya no estan
en el repo (revocar = quitar del repo + sync). Variables: `SOPS_AGE_KEY_FILE` (por defecto
`/root/.config/sops/age/keys.txt`).

## Reglas

- Contrasenas **distintas** en PRO y PRE; PRE nunca con credenciales reales de pago/SMTP.
- Las apps leen `*_FILE` o `configtree:/run/secrets/` (ver `apps/*/compose.yaml`).
- La clave age privada del servidor y la de recuperacion se guardan **fuera de linea**. Sin ellas no hay restauracion.
- `sops` no esta en los repos de Debian 12: descarga el `.deb` de https://github.com/getsops/sops/releases
  y verifica el checksum publicado antes de `dpkg -i`.
- Para rotar: `docs/runbooks/rotacion-de-secretos.md`.
