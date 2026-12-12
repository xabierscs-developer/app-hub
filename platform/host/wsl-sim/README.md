# wsl-sim: laboratorio "servidor Debian" sobre WSL2

Convierte una distro WSL2 **Debian 13** en el servidor de la plataforma (el mismo `bootstrap.sh`, `platform-up`,
compose de monitorizacion/apps, backup y secretos SOPS+age que en produccion) y usa el Windows actual como **cliente**
(el portatil del administrador). Todo lo que difiere de un servidor real esta aislado en esta carpeta y se activa
con variables/flags; los ficheros de produccion no se bifurcan (ver "Cambios en produccion" al final).

> Es una **simulacion**: sin Tailscale, sin firewall nftables cargado, sin Cloudflare, sin SAI/discos/sensores y con un
> registro local en lugar de GHCR. La tabla de diferencias esta mas abajo.

## Que queda corriendo

| Capa | Detalle |
|---|---|
| Host | Debian 13 (WSL2, systemd), sshd en `127.0.0.1:2222` (solo clave), usuario `xabierscs` (grupos `sudo`, `docker`) |
| Plataforma (`platform.service`) | Prometheus, node_exporter, cAdvisor, blackbox, Alertmanager, Loki, Alloy, Grafana, docker-socket-proxy; Caddy (CA interna) |
| Apps PRO | `appadministration` (spa + mic + executor, `docker.sock` solo en el executor) y `libreria-pro` (spa + app + MySQL) |
| PRE | `libreria-pre`: apagado; se enciende desde la API/panel (`/environments/pre/activate`) y vive en `pre.slice` |
| Registro | `registry:2` en `localhost:5000` (sustituye a GHCR; las imagenes se referencian por digest real) |
| Backups | `restic` en `/srv/backups/restic`, timers `platform-backup`/`platform-restore-test` |
| Secretos | repo SOPS+age de prueba en `/root/app-hub-secrets` (fuera de git) -> `/srv/secrets` |

URLs desde Windows (`*.localtest.me` resuelve a `127.0.0.1` por DNS publico; no se toca el `hosts`):

| URL | Servicio |
|---|---|
| `https://admin.int.localtest.me:8443/` | Panel (admin / `panel_admin_password`) |
| `https://grafana.int.localtest.me:8443/` | Grafana (admin / `grafana_password`) |
| `https://libreria.pro.int.localtest.me:8443/` | Libreria PRO por la "tailnet" |
| `https://libreria.pre.int.localtest.me:8443/` | Libreria PRE (503 "PRE apagado" si esta apagado) |
| `http://libreria.lab.localtest.me/` | Libreria PRO "publica" (el puerto 80 hace de cloudflared) |
| `http://127.0.0.1:9090` / `:9093` / `:3000` | Prometheus / Alertmanager / Grafana (diagnostico, solo loopback) |
| `ssh lab-server` | `xabierscs@127.0.0.1:2222` con `~/.ssh/id_ed25519_lab` |

Las credenciales de prueba son aleatorias y se guardan solo en `/srv/secrets` (root) y en
`%USERPROFILE%\.lab-server\credentials.txt` (fuera de cualquier repo).

## Procedimiento exacto (desde cero)

### 0. Cliente Windows

```powershell
powershell -ExecutionPolicy Bypass -File platform\host\wsl-sim\windows\install-client.ps1   # clave, alias lab-server, tarea keepalive
type $HOME\.ssh\id_ed25519_lab.pub
```

WSL apaga la distro ~15 s despues de cerrar su ultima sesion (aunque haya servicios systemd). La tarea programada
`lab-server-keepalive` (al iniciar sesion en Windows) ejecuta `wsl.exe -d Debian -u root --exec sleep infinity` y la mantiene
viva. En un Debian real no hace falta.

### 1. Servidor (como root dentro de la distro)

`/etc/wsl.conf` solo necesita `[boot] systemd=true` (no se toca nada mas: `appendWindowsPath` se deja por defecto para no
alterar la sesion del usuario; los scripts de esta carpeta fijan su propio `PATH`). Tras activarlo: `wsl --terminate Debian`
(**nunca** `wsl --shutdown`: tumbaria Docker Desktop).

```bash
git clone /mnt/d/server/app-hub /srv/platform          # o desde GitHub; los demas repos en /srv/src/<repo>
for r in libreria-punto-aparte spa-libreriapuntoaparte mic-appadministration spa-appadministration exec-appadministration; do
  git clone /mnt/d/server/$r /srv/src/$r; done
cd /srv/platform
./platform/host/bootstrap.sh --admin-user xabierscs --admin-key-file /mnt/c/Users/<usuario>/.ssh/id_ed25519_lab.pub \
    --daemon-json platform/host/wsl-sim/docker/daemon.json
bash platform/host/wsl-sim/apply-host-sim.sh        # sin nftables/tailscaled, sshd :2222, platform.env, ops de host del executor
# sops (age ya lo instala el bootstrap): binario de GitHub con checksum
V=v3.13.3; curl -fsSLO https://github.com/getsops/sops/releases/download/$V/sops-$V.linux.amd64 \
  && curl -fsSLO https://github.com/getsops/sops/releases/download/$V/sops-$V.checksums.txt \
  && grep " sops-$V.linux.amd64\$" sops-$V.checksums.txt | sha256sum -c - && install -m0755 sops-$V.linux.amd64 /usr/local/bin/sops
install -d -m0700 /root/.config/sops/age && age-keygen -o /root/.config/sops/age/keys.txt
bash platform/host/wsl-sim/make-secrets.sh --creds-out /mnt/c/Users/<usuario>/.lab-server/credentials.txt
bash platform/host/wsl-sim/build-images.sh sim-1          # caddy, libreria api/spa, mic, spa admin, executor -> registro local
#  (si se construye por partes: cat images-*.env > /srv/platform-sim-state/images-sim-1.env)
bash platform/host/wsl-sim/make-sim-hub.sh sim-1          # /srv/platform-sim (catalogo -> localhost:5000) + .env.pro/.env.pre
systemctl start platform                                   # redes, monitoring, apps PRO, Caddy
```

La CA de Caddy: `cat /srv/data/platform/caddy/data/caddy/pki/authorities/local/root.crt > %USERPROFILE%\.lab-server\caddy-root.crt`
(o `install-client.ps1 -ExportCa`).

### 2. Cliente: comprobaciones

```powershell
ssh lab-server 'hostname; docker ps'
$ca = "$HOME\.lab-server\caddy-root.crt"
# --ssl-no-revoke: schannel (curl.exe de Windows) no puede consultar la revocacion de una CA local
curl.exe --ssl-no-revoke --cacert $ca -I https://admin.int.localtest.me:8443/
curl.exe http://127.0.0.1:9090/api/v1/targets          # targets UP
. .\platform\host\wsl-sim\tests\lab-lib.ps1            # helpers de la API (login, CSRF, Idempotency-Key, esperar operaciones)
Connect-LabAdmin; (Invoke-LabApi GET /environments).Body
node platform\host\wsl-sim\tests\live-smoke.mjs        # E2E real con Edge: login, listado, logs SSE, PRE on/off, libreria (cliente + ingreso en caja)
```

Pruebas manuales equivalentes a lo verificado: `POST /environments/pre/activate|deactivate`,
`POST /apps/libreria/environments/{pre|pro}/operations {"action":"start|stop|restart|shutdown"}`,
`POST /deployments/libreria:pre/pause|unpause`, `POST /deployments/<id>/releases {"image":"localhost:5000/...@sha256:...","gitSha":"<40 hex>","ref":"refs/heads/x"}`,
`GET /deployments/libreria:pro/logs` (SSE), `GET /events` (SSE), `GET /metrics/host`, `GET /audit`,
`POST /backups/run {"reauthPassword":"...","confirm":"run-backup"}`, webhook de alertas con
`Authorization: Bearer <alertmanager_webhook_bearer>` o enviando la alerta a Alertmanager (`POST :9093/api/v2/alerts`).

Releases por digest y rollback: `bash platform/host/wsl-sim/make-release-images.sh` publica una variante buena (`v2`) y otra
defectuosa (`bad`, el contenedor sale con error); se despliegan por la API (el executor hace `docker pull` por digest al
registro local, con login) y el defectuoso termina `failed` con `rolledBackTo` = digest anterior.

## Persistencia

`platform.service` (enabled) levanta monitorizacion, apps PRO y Caddy al arrancar systemd; PRE tiene `restart: "no"` y
`platform-up` nunca lo arranca. Probado con `wsl --terminate Debian` + arranque: tras ~2 min `systemctl is-system-running` = running,
PRO en la ultima imagen liberada (`platform-up` lee el override `images/<proyecto>.env` del executor) y PRE apagado.

## Diferencias con un servidor real

| Tema | Servidor real | Simulacion WSL |
|---|---|---|
| Tailnet / acceso | Tailscale (`tailscale up`, IP 100.x), sshd y Caddy solo en esa IP, `platform-ssh-lockdown` | Sin Tailscale (requiere login interactivo). `TAILSCALE_IP=127.0.0.1`; red WSL `mirrored`: `localhost` de Windows llega a la distro. sshd en `127.0.0.1:2222`. Para pasar a real: `tailscale up`, `TAILSCALE_IP=<100.x>` en `platform.env`, quitar `PLATFORM_EDGE_DIR`/`SIM_HTTPS_PORT`, `platform-ssh-lockdown` |
| Firewall | `nftables` (`host_fw`) con DROP entrante | **No cargado** (`nft -c` valida la sintaxis en bootstrap). En WSL mirrored el trafico de localhost entra por `loopback0` y la politica DROP cortaria SSH y Caddy; tampoco hay `tailscale0` |
| Exposicion publica | `cloudflared` -> `http://caddy:80` | Sin tunel: el puerto 80 de Caddy en `127.0.0.1` hace de cloudflared (`libreria.lab.localtest.me`) |
| TLS | DNS-01 Cloudflare (certificado valido) | `tls internal` (CA local de Caddy; hay que confiar en `root.crt`). HTTPS en `:8443` (el 443 de loopback esta ocupado en esta maquina, previsiblemente por Tailscale de Windows, y en modo mirrored se comparten puertos). Mismos `sites/*.caddy`, imagen Caddy construida con el Dockerfile de produccion |
| `tailnet_only` | solo 100.64.0.0/10 y loopback | amplia a redes privadas (el origen llega NATeado por el bridge de Docker) |
| Registro de imagenes | GHCR por digest (`ghcr_readonly`) | `registry:2` en `localhost:5000`; digests reales; hub alterno `/srv/platform-sim` con `app.yaml`/`EXECUTOR_REGISTRY` apuntando al registro; `libreria:pre` con `autostart: true` para que `activate` haga algo |
| Docker | `userland-proxy: false` | `userland-proxy: true` (`wsl-sim/docker/daemon.json`): con DNAT puro `127.0.0.1:<puerto>` no responde en WSL mirrored. Contenedores en bridge **sin salida TCP a Internet** (limitacion de mirrored); los `docker build` usan `--network host`; plugins de Grafana no se descargan |
| Montajes | `/` ya es `shared` | unidad `wsl-sim-rshared.service` (`mount --make-rshared /`) para node_exporter |
| Hardware | SMART, sensores, consumo (SAI/NUT) | `smartctl-exporter` no se levanta (su target aparece `down`, como en produccion sin perfil `smart`), sin temperaturas ni potencia (`temperatures.available=false`), sin NUT; node_exporter ve los discos 9p de Windows (alerta `HostDiskFillingUp` sobre `/mnt/e`: ruido de WSL) |
| Reinicio | el servidor arranca solo | la distro se apaga a los ~15 s sin sesiones: tarea `lab-server-keepalive` |
| Secretos | repo privado SOPS+age | repo de prueba local generado por `make-secrets.sh` (SOPS+age reales) |
| Recursos | 16+ GB tipicos | ~7,7 GB compartidos con Docker Desktop; todo corre (Loki y Alloy incluidos), ~2,5-3 GB en uso con PRE apagado |

## Destruir / reiniciar el laboratorio

```bash
systemctl stop platform; docker rm -f $(docker ps -aq); docker network prune -f   # parar y limpiar contenedores
rm -rf /srv/data/{pro,pre} /srv/data/platform /srv/backups/* /srv/platform-sim /srv/platform-sim-state   # datos (DESTRUCTIVO)
bash /srv/platform/platform/host/prepare-dirs.sh && bash /srv/platform/platform/host/wsl-sim/apply-host-sim.sh   # estructura limpia
```

Rearranque sin borrar nada: `wsl --terminate Debian` y `Start-ScheduledTask lab-server-keepalive`.
Eliminar el cliente: `Unregister-ScheduledTask lab-server-keepalive`, quitar el bloque `Host lab-server` de `~\.ssh\config`
y borrar `~\.ssh\id_ed25519_lab*` y `~\.lab-server\`. **No** hace falta `wsl --unregister` salvo que quieras la distro virgen.

## Cambios en produccion que salieron de esta prueba

Fallos reales encontrados al ejecutar de verdad el codigo de produccion (corregidos en sus ficheros, no en el overlay):

- `bootstrap.sh`: `iotop-nox` no existe en Debian 13 -> `iotop-c`; nueva opcion `--daemon-json`; `textfile` con 0755 (node_exporter no leia las metricas de backup y `BackupMetricMissing` no se resolvia); `prepare-dirs.sh` lo cubre tambien.
- `platform-up.sh`: `SECRETS_DIR`/`DATA_DIR` de `platform.env` (`/srv/secrets/platform`, `/srv/data/platform`) se exportaban al entorno y pisaban los de cada app; ahora se quitan en `compose_app`. Lee ademas `images/<proyecto>.env` del executor (si no, tras un reinicio volvia a las imagenes del `.env`); ganchos opcionales `PLATFORM_APPS_ROOT`/`PLATFORM_EDGE_DIR`; no espera a `tailscale0` si `TAILSCALE_IP` es loopback.
- `edge/compose.yaml`: Caddy hace `bind {$TAILSCALE_IP}` dentro del contenedor (bridge): esa IP no existe alli y Caddy no arrancaba. El contenedor recibe `TAILSCALE_IP=0.0.0.0`; el host sigue publicando 443 solo en la IP de Tailscale.
- `monitoring/compose.yaml`: Alloy no podia escribir `/var/lib/alloy` (root sin `DAC_OVERRIDE`) -> `user: 473:473`; `docker-socket-proxy` con `NETWORKS=1` (discovery.docker lo necesita).
- `secrets-sync.sh`: soporte de propietario/modo por clave (`.owner.<clave>`, `.mode.<clave>`) y del directorio especial `_` (ficheros planos en `/srv/secrets/platform`); sin ello los secretos de plataforma (grafana 472, alertmanager 65534) no se podian expresar.
- `backup/restore-test.sh`: esperaba a MySQL con `mysqladmin ping`, que responde con el servidor temporal de inicializacion -> carrera "Access denied"; ahora espera una consulta autenticada.
- `backup/restic.env.example`: un `\n` literal fusionaba `BACKUP_PATHS` con un comentario.
- `spa-appadministration/Dockerfile`: nginx renderizaba su configuracion en `/etc/nginx/conf.d` (el compose usa `read_only: true`) -> el contenedor no arrancaba; ahora usa `/tmp` como la SPA de libreria.

Hallazgos sin corregir (decision del equipo): 2 tests de `mic` (`ApplicationServicesTest`: `auditRecordsEveryMutatingAction`,
`rollbackWithoutPreviousRelease...`) dependen de temporizacion y fallan dentro de `mvn verify` del Dockerfile en esta maquina
(`build-images.sh` los omite; `MIC_RUN_TESTS=1` los mantiene); en el catalogo, `libreria:pre` con `autostart: false` hace que
`activate` no arranque nada; los `.env` de los composes de las apps (`DATA_DIR`, `SECRETS_DIR`) comparten nombre con `platform.env`.