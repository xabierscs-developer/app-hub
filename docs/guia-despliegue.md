# Guía de despliegue de la plataforma y todas las apps

De un equipo sin nada a la plataforma, el panel de administración, la librería y finance funcionando.
Complementa los runbooks de `docs/runbooks/` y los README de cada app; si algo difiere, mandan esos documentos.

> Esta guía se ha elaborado a partir de la documentación y los ficheros del repositorio. Los comandos no se han
> ejecutado en un servidor real. Sustituye todo lo que aparece entre `<...>`.

## Índice

0. [Valores que necesitas antes de empezar](#0-valores-que-necesitas-antes-de-empezar)
1. [Configuración desde cero del Debian](#1-configuración-desde-cero-del-debian)
2. [Plataforma](#2-plataforma)
3. [Panel de administración](#3-panel-de-administración)
4. [Tokens CI y GitHub](#4-tokens-ci-y-github)
5. [Librería](#5-librería)
6. [Finance](#6-finance)
7. [Primer despliegue y verificación](#7-primer-despliegue-y-verificación)
8. [Problemas frecuentes](#8-problemas-frecuentes)
9. [Probar ramas sin integrarlas](#9-probar-ramas-sin-integrarlas-en-develop)

## Orden recomendado

`Debian (1)` → `Plataforma (2)` → `Panel (3)` → `Tokens y GitHub (4)` → `Librería (5)` → `Finance (6)` → `Despliegue (7)`.
Los tokens CI solo se pueden crear cuando el panel ya funciona; por eso GitHub va después.

## 0. Valores que necesitas antes de empezar

| Valor | Para qué | Dónde se obtiene |
|---|---|---|
| `<TS_HOSTNAME>` | Nombre MagicDNS completo del servidor (`minipc.tail1234.ts.net`), sin punto final | `tailscale status --json \| jq -r .Self.DNSName` (secc. 2.4) |
| `<usuario>` | Usuario administrador del Debian (no `root`) | Lo eliges |
| Clave SSH pública | Acceso al servidor | `ssh-keygen -t ed25519` en tu portátil |
| Cuenta de Tailscale | Acceso privado y CI | tailscale.com |
| `TS_OAUTH_CLIENT_ID` / `TS_OAUTH_SECRET` | La CI entra al tailnet | Consola de Tailscale (§4) |
| Cuenta de GitHub con `gh` | Repos, secretos y entornos | `gh auth login` |

En tu portátil necesitas `git`, `gh`, `age` y `sops`.

## 1. Configuración desde cero del Debian

Objetivo: un Debian 12 o 13 sin interfaz gráfica, con discos, usuario, SSH por clave y actualizaciones automáticas.
Tras esta sección se ejecuta `bootstrap.sh` (§2), que instala Docker, Tailscale y deja el firewall preparado.

### 1.1 Hardware y BIOS

- CPU x86_64 con 8 GB de RAM como mínimo recomendado (la plataforma, PRO y PRE bajo demanda).
- Un disco NVMe/SSD para el sistema y los datos, y un **segundo disco** (USB o SATA) para copias de seguridad.
- BIOS: activa el arranque automático tras un corte de luz (*Restore on AC power loss = Power On*) y desactiva el
  arranque seguro si te da problemas con el instalador.

### 1.2 Instalador

1. Descarga la ISO *netinst* de Debian 12 (bookworm) o 13 (trixie) desde debian.org y grábala en un USB.
2. Arranca el equipo desde el USB y elige **Install** (no *Graphical*).
3. Idioma, país y teclado. Pon el nombre del equipo, p. ej. `minipc`. Deja el dominio vacío.
4. Define la contraseña de `root` o déjala en blanco para que el instalador cree `sudo` por ti. Crea el usuario `<usuario>`.
5. **Particiones**, con el disco del sistema:
   - Opción *Guiado - usar todo el disco* con **una sola partición** para `/` (ext4) es suficiente.
   - Con cifrado de disco (LUKS) se necesita teclear la contraseña tras cada reinicio. Si el servidor debe arrancar
     solo, no lo actives.
   - Sin `swap` grande: 2 GB bastan.
6. **Selección de software**: marca **solo** «servidor SSH» y «utilidades estándar del sistema». Desmarca el entorno de escritorio.
7. Instala GRUB en el disco del sistema. Reinicia y retira el USB.

### 1.3 Primer acceso y red

```bash
ssh <usuario>@<ip-lan>                       # desde tu portátil
sudo -v                                      # si pide contraseña y falla: su -  ->  apt install sudo  ->  usermod -aG sudo <usuario>
ip -br a                                     # confirma la IP
```

Reserva en el router una **IP fija** para el servidor (reserva DHCP por MAC). No abras ningún puerto en el router: el
acceso se hará solo por Tailscale (conexión saliente); no hay exposición pública.

### 1.4 Acceso SSH por clave

Desde tu portátil:

```bash
ssh-keygen -t ed25519 -C "minipc"            # si aún no tienes clave
ssh-copy-id <usuario>@<ip-lan>
ssh <usuario>@<ip-lan>                       # debe entrar sin contraseña
```

Guarda el fichero `.pub`: lo pedirá `bootstrap.sh` (`--admin-key-file`). **No desactives el acceso por contraseña a mano**:
lo hace `platform-ssh-lockdown` más adelante, y solo tras comprobar que Tailscale funciona.

### 1.5 Sistema al día y paquetes básicos

```bash
sudo apt-get update && sudo apt-get -y full-upgrade
sudo apt-get install -y git curl ca-certificates gnupg jq unzip ntfs-3g
sudo timedatectl set-timezone Europe/Madrid
timedatectl                                  # reloj sincronizado
```

`bootstrap.sh` instala también `chrony`, `unattended-upgrades`, `nftables`, Docker y Tailscale.

### 1.6 Segundo disco para copias (`/srv/backups`)

Identifica el disco y formatéalo **solo si es nuevo** (esto borra todo lo que contenga):

```bash
lsblk -f                                     # localiza el disco de backups, p. ej. /dev/sdb
sudo parted /dev/sdb --script mklabel gpt mkpart backups ext4 0% 100%
sudo mkfs.ext4 -L backups /dev/sdb1
sudo mkdir -p /srv/backups
sudo blkid /dev/sdb1                         # copia el UUID
echo 'UUID=<uuid> /srv/backups ext4 defaults,noatime,nofail 0 2' | sudo tee -a /etc/fstab
sudo mount -a && findmnt /srv/backups
```

`nofail` evita que el servidor se quede sin arrancar si el disco no está. Comprueba que el disco de backups es **distinto**
del de datos: `lsblk -f`.

### 1.7 Comprobaciones finales antes de continuar

```bash
lsb_release -a                               # Debian 12 o 13
findmnt /srv/backups                         # montado
ssh <usuario>@<ip-lan>                       # entra con clave
systemctl is-active ssh                      # active
```

## 2. Plataforma

### 2.1 Clonar `app-hub` y ejecutar el bootstrap

```bash
sudo git clone https://github.com/xabierscs-developer/app-hub.git /srv/platform
cd /srv/platform && sudo git checkout develop
sudo ./platform/host/bootstrap.sh --admin-user <usuario> --admin-key-file /ruta/clave.pub
# opcionales: --with-nut (SAI) --with-fail2ban | --with-crowdsec
docker compose version && tailscale version
systemctl is-active nftables chrony unattended-upgrades
```

`nftables` aún no carga reglas: es intencionado. Crea también los directorios de datos con sus propietarios.

### 2.2 Tailscale (antes de cerrar nada)

```bash
sudo tailscale up --ssh=false --hostname=minipc --advertise-tags=tag:server
tailscale ip -4                              # apunta esta IP: es TAILSCALE_IP
```

En la consola de Tailscale: autoriza el nodo, desactiva la caducidad de clave del tag del servidor y define las ACL:

```json
{ "tagOwners": { "tag:ci": ["autogroup:admin"], "tag:server": ["autogroup:admin"] },
  "acls": [ { "action": "accept", "src": ["tag:ci"], "dst": ["tag:server:443,8443,8444,9443,9444"] } ] }
```

En *Settings → OAuth clients* crea uno con el permiso **Keys → Auth keys: write** y el tag `tag:ci`. Guarda su ID y
secreto: serán `TS_OAUTH_CLIENT_ID` y `TS_OAUTH_SECRET`.

### 2.3 Cerrar SSH y activar el firewall sin perder el acceso

1. Desde **otro equipo** de la tailnet comprueba: `ssh <usuario>@<ip-tailscale>`.
2. En el servidor: `sudo platform-ssh-lockdown`. Abre una **segunda** sesión por la IP de Tailscale para confirmar.
3. `sudo systemctl restart nftables && sudo nft list table inet host_fw`.
4. Desde la LAN, fuera de Tailscale, `nc -zv <ip-lan> 22` debe fallar. Por Tailscale, SSH sigue funcionando.
5. Si pierdes el acceso: consola física y `sudo systemctl stop nftables`.

### 2.4 MagicDNS, HTTPS y nombre del servidor

No hay dominio propio ni exposición pública: todo se sirve con UN nombre MagicDNS y UN PUERTO POR APP, solo en la tailnet.

1. En la consola de Tailscale, **DNS**: activa **MagicDNS** y, en el mismo apartado, **HTTPS Certificates**. Sin esto Caddy no obtiene certificados.
2. En el servidor averigua el nombre completo (sin punto final) y la IP:

```bash
tailscale status --json | jq -r .Self.DNSName | sed 's/\.$//'    # -> TS_HOSTNAME, p. ej. minipc.tail1234.ts.net
tailscale ip -4                                                   # -> TAILSCALE_IP
tailscale cert "$(tailscale status --json | jq -r .Self.DNSName | sed 's/\.$//')"   # prueba opcional de emisión
```

3. Caddy pide los certificados al `tailscaled` del host con `get_certificate tailscale`: el compose del edge monta el
   socket `/var/run/tailscale/tailscaled.sock` en el contenedor (montaje normal, no `:ro`). No hace falta plugin DNS ni token.

URLs y puertos (Caddy escucha en la IP de Tailscale):

| App | URL | Origen / host que debe permitir la app |
|---|---|---|
| Panel de administración (+ `/api`) | `https://<TS_HOSTNAME>` (443) | `ADMIN_ORIGIN=https://<TS_HOSTNAME>` |
| Grafana | `https://<TS_HOSTNAME>:3443` | `GRAFANA_ROOT_URL=https://<TS_HOSTNAME>:3443` |
| Finance PRO | `https://<TS_HOSTNAME>:8443` | `FINANCE_ORIGIN=https://<TS_HOSTNAME>:8443` |
| Finance PRE | `https://<TS_HOSTNAME>:8444` | `FINANCE_ORIGIN=https://<TS_HOSTNAME>:8444` |
| Librería PRO | `https://<TS_HOSTNAME>:9443` | `PAPELERIA_ALLOWED_HOSTS=<TS_HOSTNAME>:9443` |
| Librería PRE | `https://<TS_HOSTNAME>:9444` | `PAPELERIA_ALLOWED_HOSTS=<TS_HOSTNAME>:9444` |

> **Cookies.** Las cookies del navegador no aislan por puerto, y PRO y PRE comparten host. Cada app usa un nombre de
> cookie distinto en PRE: finance con `FINANCE_COOKIE_NAME` (`finance_session` en PRO, `finance_pre_session` forzado en
> PRE) y la librería con `PAPELERIA_OPERATOR_COOKIE` (`papeleria_operator` en PRO, `papeleria_operator_pre` forzado en
> PRE). Requiere la versión de la librería que incluye esa variable; con una imagen anterior se ignora y PRO/PRE
> vuelven a compartir cookie (solo habría que volver a indicar el operario al cambiar de entorno).

Valores para CI: `ADMIN_API_URL=https://<TS_HOSTNAME>/api/administration/v1`; `SMOKE_URL` = URL de la tabla de la app y entorno.

### 2.5 Configuración de la plataforma

```bash
sudo mkdir -p /etc/platform
sudo cp /srv/platform/platform/host/platform.env.example /etc/platform/platform.env
sudoedit /etc/platform/platform.env
```

Valores a cambiar:

```
TS_HOSTNAME=<TS_HOSTNAME>
TAILSCALE_IP=<ip de tailscale>
GRAFANA_ROOT_URL=https://<TS_HOSTNAME>:3443
PRO_APPS="appadministration:appadministration"
```

Deja `PRO_APPS` solo con el panel por ahora (ver el aviso de §7). Los upstreams (`ADMIN_*`, `LIBRERIA_*`, `FINANCE_*`)
no se tocan. Después:

```bash
sudo cp /srv/platform/platform/backup/restic.env.example /etc/platform/restic.env
sudo chmod 0600 /etc/platform/restic.env && sudoedit /etc/platform/restic.env
```

### 2.6 Secretos: repo privado, SOPS y age

Los secretos viven cifrados en un repositorio **privado** `app-hub-secrets`; el servidor los descifra a `/srv/secrets/`.

```bash
# En el servidor: clave age. Guarda una copia OFFLINE (sin ella no hay restauración)
sudo install -d -m 0700 /root/.config/sops/age
sudo age-keygen -o /root/.config/sops/age/keys.txt && sudo chmod 0600 /root/.config/sops/age/keys.txt
sudo grep 'public key' /root/.config/sops/age/keys.txt         # recipient del servidor

# En tu portátil: tu propia clave y el repo
age-keygen -o ~/.config/sops/age/keys.txt
gh repo create <org>/app-hub-secrets --private --clone
cp /srv/platform/platform/secrets/.sops.yaml app-hub-secrets/   # añade tus dos claves públicas
```

`sops` no está en los repos de Debian 12: descarga el `.deb` de https://github.com/getsops/sops/releases y verifica el
checksum. Para crear un secreto: `sops <ruta>.sops.yaml` (se cifra al guardar; el contenido es `<clave>: "<valor>"`).
Genera valores fuertes con:

```bash
/srv/platform/platform/secrets/gen-secret.sh -n 32          # alfanumérico, sin salto de línea final
```

Secretos de la plataforma (carpeta `<env>/_/` escribe directamente en `/srv/secrets/<env>/`):
`platform/_/grafana_admin_password` (`.owner.grafana_admin_password` = `472:472`), `platform/_/restic_password`
y `platform/_/alertmanager_webhook_secret` (`65534:65534`, `0400`, mismo valor que el `webhook_secret` del panel).

Sincronizar en el servidor:

```bash
sudo git clone git@github.com:<org>/app-hub-secrets.git /root/app-hub-secrets
sudo /srv/platform/platform/secrets/secrets-sync.sh --src /root/app-hub-secrets
sudo ls -l /srv/secrets/platform
```

## 3. Panel de administración

Tres servicios: `spa-appadministration`, `mic-appadministration` y `exec-appadministration` (el único con `docker.sock`).

### 3.1 Publicar las imágenes

Haz push a `develop` en los tres repos (o `gh workflow run ci-cd -R <org>/<repo> --ref develop`) y espera a que acabe
el job `image`. Obtén los digests:

```bash
docker buildx imagetools inspect ghcr.io/<org>/mic-appadministration:develop   | grep Digest
docker buildx imagetools inspect ghcr.io/<org>/spa-appadministration:develop   | grep Digest
docker buildx imagetools inspect ghcr.io/<org>/exec-appadministration:develop  | grep Digest
```

Los paquetes de GHCR nacen privados. Dos opciones: hacerlos públicos (*Package settings → Change visibility*) o
dejarlos privados y dar al executor el secreto `ghcr_readonly` y al host un `docker login ghcr.io` con un PAT `read:packages`.

### 3.2 Secretos del panel

En `app-hub-secrets`, carpeta `pro/appadministration/`, con `.owner` = `10001:10002` y `.mode` = `0440`:

| Fichero | Contenido |
|---|---|
| `admin_password` | Contraseña del administrador inicial (≥ 12 caracteres) |
| `executor_token` | Token Bearer compartido entre `mic` y el executor |
| `admin_secret_key` | Clave AES-GCM de los secretos de canales (≥ 16 bytes) |
| `webhook_secret` | Secreto del webhook de Alertmanager |
| `ghcr_readonly` | `usuario:token` con `read:packages` (solo si los paquetes son privados) |

```bash
sudo git -C /root/app-hub-secrets pull
sudo /srv/platform/platform/secrets/secrets-sync.sh --src /root/app-hub-secrets
```

### 3.3 Configuración y arranque

```bash
cd /srv/platform/apps/appadministration
sudo cp .env.pro.example .env.pro
getent group docker | cut -d: -f3                  # -> DOCKER_GID
sudoedit .env.pro
#   APPHUB_HOST_PATH=/srv/platform
#   ADMIN_ORIGIN=https://<TS_HOSTNAME>
#   DOCKER_GID=<valor anterior>
#   ADMIN_MIC_IMAGE / ADMIN_SPA_IMAGE / ADMIN_EXECUTOR_IMAGE = ghcr.io/<org>/<repo>@sha256:<digest>

sudo docker network create edge ; sudo docker network create plat      # si no existen
sudo docker compose --env-file .env.pro config --quiet
sudo docker compose --env-file .env.pro pull
sudo docker compose --env-file .env.pro up -d --wait
```

### 3.4 Arrancar la plataforma completa

```bash
sudo systemctl start platform
sudo platform-up status
curl -fsS http://127.0.0.1:9090/-/ready ; curl -fsS http://127.0.0.1:3000/api/health
sudo cp /srv/platform/apps/appadministration/prometheus-target.example.yml \
        /srv/data/platform/prometheus-targets/app-appadministration.yml
```

Abre `https://<TS_HOSTNAME>` desde la tailnet. Usuario `admin`, contraseña `admin_password`. **Cámbiala** y rota el
secreto (`docs/runbooks/rotacion-de-secretos.md`).

## 4. Tokens CI y GitHub

### 4.1 Tokens CI

En el panel, *Tokens CI* (el secreto solo se muestra una vez). Crea dos por app:

```json
{ "name": "github-actions-<app>-pre", "scopes": ["release:pre"], "expiresAt": "2027-06-01T00:00:00Z", "deploymentIds": ["<app>:pre"] }
{ "name": "github-actions-<app>-pro", "scopes": ["release:pro"], "expiresAt": "2027-06-01T00:00:00Z", "deploymentIds": ["<app>:pro"] }
```

`<app>` es `libreria` y `finance`. El panel solo tiene PRO: un token `release:pro` con `appadministration:pro`.
Rota antes de `expiresAt` y revoca desde el panel.

### 4.2 Secretos, variables y entornos en GitHub

Repos implicados: `mic-finance`, `spa-finance`, `libreria-punto-aparte`, `spa-libreriapuntoaparte`,
`mic-appadministration`, `spa-appadministration` y `exec-appadministration`.

```bash
ORG=<org>
# $1=repo  $2=URL de PRE (vacío si no hay PRE)  $3=URL de PRO
set_env () {
  gh secret set TS_OAUTH_CLIENT_ID -R $ORG/$1
  gh secret set TS_OAUTH_SECRET    -R $ORG/$1
  gh api -X PUT repos/$ORG/$1/environments/production
  gh variable set ADMIN_API_URL -R $ORG/$1 --env production --body "https://<TS_HOSTNAME>/api/administration/v1"
  gh variable set SMOKE_URL     -R $ORG/$1 --env production --body "$3"
  gh secret set DEPLOY_TOKEN_PRO -R $ORG/$1 --env production         # pega el token release:pro
  if [ -n "$2" ]; then
    gh api -X PUT repos/$ORG/$1/environments/pre
    gh variable set ADMIN_API_URL -R $ORG/$1 --env pre --body "https://<TS_HOSTNAME>/api/administration/v1"
    gh variable set SMOKE_URL     -R $ORG/$1 --env pre --body "$2"
    gh secret set DEPLOY_TOKEN_PRE -R $ORG/$1 --env pre              # pega el token release:pre
  fi
}
set_env mic-finance "https://<TS_HOSTNAME>:8444" "https://<TS_HOSTNAME>:8443"
set_env spa-finance "https://<TS_HOSTNAME>:8444" "https://<TS_HOSTNAME>:8443"
# libreria: set_env <repo> "https://<TS_HOSTNAME>:9444" "https://<TS_HOSTNAME>:9443"   (API y SPA)
```

En la web de cada repo, **Settings → Environments**:

- `production`: activa *Required reviewers* y restringe las ramas a `main` y `v*`.
- `pre`: restringe las ramas a `develop`, `main` y `v*`.
- Protección de `main`: PR obligatorio y checks `test` y `quality`.

## 5. Librería

Secretos en `app-hub-secrets`: `{pro,pre}/libreria/{db_password,db_root_password}.sops.yaml` con `.owner` = `999:10001`
y `.mode` = `0440`. Luego `secrets-sync.sh`.

```bash
cd /srv/platform/apps/libreria-punto-aparte
sudo cp .env.pro.example .env.pro && sudo cp .env.pre.example .env.pre
sudoedit .env.pro .env.pre
#   PRO: PAPELERIA_ALLOWED_HOSTS=<TS_HOSTNAME>:9443      PRE: PAPELERIA_ALLOWED_HOSTS=<TS_HOSTNAME>:9444
sudo cp prometheus-target.example.yml /srv/data/platform/prometheus-targets/app-libreria.yml
```

Si la librería ya funciona en tu servidor con otras variables, no cambies sus `.env`.

## 6. Finance

Secretos: `{pro,pre}/finance/{db_password,db_root_password,admin_password}.sops.yaml`, con valores distintos en PRO y PRE.
`.owner` = `999:10001`, `.mode` = `0440`; para `admin_password`: `.owner.admin_password` = `10001:10001`,
`.mode.admin_password` = `0400`.

```bash
sudo /srv/platform/platform/secrets/secrets-sync.sh --src /root/app-hub-secrets
sudo ls -l /srv/secrets/{pro,pre}/finance                       # 3 ficheros por entorno

cd /srv/platform/apps/finance
sudo cp .env.pro.example .env.pro && sudo cp .env.pre.example .env.pre
sudoedit .env.pro     # FINANCE_ORIGIN=https://<TS_HOSTNAME>:8443       FINANCE_ADMIN_EMAIL=<email>
sudoedit .env.pre     # FINANCE_ORIGIN=https://<TS_HOSTNAME>:8444   FINANCE_ADMIN_EMAIL=<email>
sudo cp prometheus-target.example.yml /srv/data/platform/prometheus-targets/app-finance.yml
```

`FINANCE_SEED_DEMO` es `true` solo en PRE (lo fuerza `compose.pre.yaml`) y `false` en PRO. No cargues datos demo en PRO.
Puertos publicados en loopback: 8083 (PRO) y 8084 (PRE).

## 7. Primer despliegue y verificación

> **Aviso.** No añadas `libreria-punto-aparte:libreria-pro` ni `finance:finance-pro` a `PRO_APPS` hasta que su primer
> release de PRO haya escrito las imágenes en `.env.pro`. Las variables de imagen son obligatorias en el Compose y
> `platform` fallaría al arrancar. Primero despliega y después añádelas para que arranquen con el sistema.

Despliegue: push a `develop` publica la imagen y despliega a PRE; merge a `main`, aprobación manual y despliegue a PRO.

```bash
gh workflow run ci-cd -R <org>/mic-finance --ref develop
gh workflow run ci-cd -R <org>/spa-finance --ref develop
gh run watch -R <org>/mic-finance
```

Los dos repos de una misma app (API y SPA) despliegan en paralelo: uno puede recibir `409` y reintenta. Es normal.

Tras el primer PRO de cada app:

```bash
sudoedit /etc/platform/platform.env
#  PRO_APPS="appadministration:appadministration libreria-punto-aparte:libreria-pro finance:finance-pro"
sudo systemctl restart platform
```

Verificación:

```bash
curl -fsS https://<TS_HOSTNAME>:8444/healthz
docker ps --filter name=finance-pre
docker logs finance-pre-app-1 --tail 50
sudo systemctl start platform-backup.service
sudo systemctl start platform-restore-test.service
sudo reboot                           # al volver: plataforma y PRO arriba, PRE apagado
systemctl list-timers | grep -E 'backup|trivy|prune'
```

Desde fuera de la tailnet (p. ej. con Tailscale parado en el portátil) ninguna de las URLs de la secc. 2.4 debe responder:
no hay exposición pública. El firewall (`nftables.conf`) no necesita cambios para los puertos 3443, 8443, 8444, 9443 y
9444: acepta todo lo que entra por `tailscale0` y descarta lo DNATeado de otras interfaces; Docker publica solo en
`TAILSCALE_IP`.

Finance PRE trae datos de demostración: entra con `FINANCE_ADMIN_EMAIL` y la contraseña de `pre/finance/admin_password`.

### Primera comprobación en el Debian: certificados de Tailscale

Es lo único del edge que no se ha podido probar sin un servidor real. Tras `systemctl start platform`:

```bash
docker logs edge-caddy-1 --tail 50 | grep -iE 'tailscale|certificate|error'
curl -vI https://<TS_HOSTNAME>/ 2>&1 | grep -iE 'subject|issuer|HTTP/'      # desde otro equipo de la tailnet
```

Si Caddy no consigue el certificado (`permission denied` o similar sobre `tailscaled.sock`), prueba en el host
`sudo tailscale set --operator=root` y reinicia el edge (`docker restart edge-caddy-1`). Confirma también que
**HTTPS Certificates** está activo en la consola de Tailscale (§2.4).

## 8. Problemas frecuentes

| Síntoma | Causa probable |
|---|---|
| El CI falla en `deploy-*` | Falta un secreto o variable, o el token no incluye `<app>:<env>` en `deploymentIds` |
| `unknown app` o catálogo sin `finance` | El clon de `/srv/platform` no está en `develop` actualizado (`git pull`) |
| No baja la imagen | Paquete GHCR privado sin `docker login` ni `ghcr_readonly`, o paquete no vinculado al repo |
| `app` de finance en `unhealthy` | Su healthcheck usa `curl`: comprueba que la imagen de `mic-finance` lo incluya |
| La web no carga | `TS_HOSTNAME` incorrecto, MagicDNS/HTTPS Certificates desactivados, socket de tailscaled no montado, upstreams de Caddy en `platform.env` o logs del contenedor `spa` |
| `platform` no arranca | Una app de `PRO_APPS` sin imagen escrita en su `.env.pro` (ver el aviso de §7) |
| Pérdida de acceso SSH tras el firewall | Consola física y `sudo systemctl stop nftables` |

**Rollback:** `scripts/deploy.sh rollback <app> pro` o desde el panel. No revierte la base de datos: las migraciones deben
ser compatibles hacia atrás (expand/contract). El panel es autogestionado y su API normal no permite pararlo ni
reiniciarlo; para emergencias usa `docker compose` directamente en el host o `DEPLOY_MODE=ssh scripts/deploy.sh`.

## Puntos sin verificar

- **Certificados de Tailscale en Caddy:** nunca se ha arrancado el edge con un `tailscaled` real. No está comprobado que
  `get_certificate tailscale` obtenga el certificado desde el contenedor (`user: root`, `cap_drop: [ALL]`, socket montado).
  Puede hacer falta `tailscale set --operator=root` o ajustar permisos del socket. Es lo primero que hay que probar en el
  Debian (§7, «Primera comprobación»).
- El healthcheck con `curl` de `app` en finance se copió del patrón de la librería y no se ha probado con la imagen real.
- No se ha probado el Compose de finance con MySQL, API y SPA arrancados juntos.
- No se ha comprobado en una instancia real que `PAPELERIA_OPERATOR_COOKIE` y `FINANCE_COOKIE_NAME` lleguen a la app.
- La simulación en WSL (`platform/host/wsl-sim`) solo se ha validado en sintaxis, no se ha arrancado.
- Los comandos de esta guía no se han ejecutado en un Debian real.

## 9. Probar ramas sin integrarlas en develop

Ver [Desplegar ramas manualmente a PRE](manual-pre.md) para la configuración obligatoria y los pasos de UI/CLI. En Actions se selecciona **Use workflow from: develop** y `source-ref=feature/...`; los workflows privilegiados permanecen en la rama protegida. Se puede desplegar frontend o backend por separado y restaurar cada uno con `source-ref=develop`. Los cambios coordinados se aplican primero al backend compatible y después al frontend.

Los secretos de Tailscale y deploy deben estar en los environments, con las restricciones documentadas; no ampliar las ramas de `pre` a features. Consultar el resumen de Actions y las releases del panel para conocer las versiones. Para rollback y promoción a PRO, seguir los procedimientos de la misma guía. Este flujo no crea PRE para AppAdministration.
