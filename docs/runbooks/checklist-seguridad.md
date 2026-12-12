# Checklist de seguridad

Revisalo tras instalar y cada trimestre. Cada punto lleva su comprobacion.

## Host
- [ ] SSH solo por clave y sin root: `sudo sshd -T | grep -Ei 'passwordauthentication|permitrootlogin|allowusers|listenaddress'`
- [ ] sshd limitado a la IP Tailscale: `ss -tlnp | grep ':22'`
- [ ] Firewall activo con DROP: `sudo nft list table inet host_fw | head -20`
- [ ] Sin puertos expuestos desde fuera: `nmap -Pn <ip-publica>` (desde Internet) y `nmap <ip-lan>` (desde LAN) = todo filtrado
- [ ] Puertos de Docker solo en loopback/Tailscale: `docker ps --format '{{.Names}} {{.Ports}}' | grep -v '127.0.0.1\|100\.'` (nada con `0.0.0.0`)
- [ ] `unattended-upgrades` activo: `systemctl is-active unattended-upgrades; sudo unattended-upgrade --dry-run -d | tail`
- [ ] Hora sincronizada: `chronyc tracking`
- [ ] SMART sano: `sudo smartctl -H /dev/nvme0n1` (y disco de backups)
- [ ] Disco de backups distinto del de datos y montado: `findmnt /srv/backups`
- [ ] `/srv/secrets` 0700 root y ficheros 0400: `sudo find /srv/secrets -type f ! -perm 0400`
- [ ] fail2ban/CrowdSec activo si expones algo directo

## Docker
- [ ] `daemon.json` aplicado: `docker info | grep -Ei 'live restore|logging driver'`
- [ ] Ningun contenedor monta `docker.sock` salvo el `executor` de appadministration (y `docker-socket-proxy`, solo lectura de contenedores); `mic` NO lo monta: `docker ps -q | xargs docker inspect -f '{{.Name}} {{range .Mounts}}{{.Source}} {{end}}' | grep docker.sock`
- [ ] Contenedores con `cap_drop: [ALL]`, `no-new-privileges`, usuario no root: `docker ps -q | xargs docker inspect -f '{{.Name}} {{.HostConfig.CapDrop}} {{.HostConfig.SecurityOpt}} {{.Config.User}}'`
- [ ] Limites de memoria en todos: `docker stats --no-stream`
- [ ] PRE/PRO sin red compartida: `docker network inspect pre_back pro_back -f '{{.Name}} {{range .Containers}}{{.Name}} {{end}}'`
- [ ] Imagenes fijadas por version/digest; ultimo informe Trivy sin criticos: `ls -t /srv/data/platform/trivy | head -1`

## Exposicion y TLS
- [ ] Admin, Grafana y PRE solo desde tailnet: desde fuera de la tailnet `curl -sk https://admin.int.<dominio>` no conecta
- [ ] Cabeceras de seguridad en la web publica: `curl -sI https://libreria.<dominio> | grep -Ei 'strict-transport|x-content-type|x-frame'`
- [ ] Rate limit activo: rafaga de 200 peticiones devuelve 429
- [ ] Certificados validos > 14 dias (alertas `CertificateExpiringSoon` sin disparar)
- [ ] Cloudflare: WAF/bot fight activos, token con permisos minimos (solo DNS de esa zona)
- [ ] Tailscale: ACL por tags, aprobacion de dispositivos, MFA

## Secretos y accesos
- [ ] Nada secreto en Git: `gitleaks detect` en app-hub y repos de app
- [ ] Secretos distintos PRO/PRE; rotados segun `rotacion-de-secretos.md`
- [ ] Clave age y `restic_password` guardadas fuera de linea; dos personas/dispositivos saben donde
- [ ] 2FA en GitHub, Cloudflare, Tailscale y registrador del dominio

## Backups y monitorizacion
- [ ] Backup < 25 h: Prometheus `time() - backup_last_success_timestamp`
- [ ] Prueba de restauracion < 40 dias: `restore_test_last_success_timestamp`
- [ ] Copia remota cifrada configurada y `restic -r <remoto> snapshots` lista snapshots recientes
- [ ] Alertas llegan al receptor: `curl -XPOST http://127.0.0.1:9093/api/v2/alerts -H 'Content-Type: application/json' -d '[{"labels":{"alertname":"Prueba","severity":"info"}}]'`
- [ ] Journald y logs de contenedores con rotacion: `journalctl --disk-usage`
