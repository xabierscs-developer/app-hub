#!/usr/bin/env bash
# Simulacion WSL2: genera el "hub alterno" /srv/platform-sim (solo apps/) a partir de /srv/platform:
#  - app.yaml con repos de imagen apuntando al registro local (localhost:5000) en vez de ghcr.io
#  - EXECUTOR_REGISTRY del compose de appadministration -> localhost:5000
#  - .env.pro/.env.pre (sin secretos) con los digests reales de /srv/platform-sim-state/images-<TAG>.env
# El catalogo de produccion (/srv/platform/apps) no se toca. Uso: make-sim-hub.sh [TAG] (como root)
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
TAG="${1:-sim-1}"
HUB="${PLATFORM_ROOT:-/srv/platform}"
SIM=/srv/platform-sim
REG=localhost:5000
IMAGES="/srv/platform-sim-state/images-$TAG.env"
[[ -r "$IMAGES" ]] || { echo "falta $IMAGES (ejecuta build-images.sh $TAG)" >&2; exit 1; }
# shellcheck disable=SC1090
set -a
# shellcheck disable=SC1090
. "$IMAGES"
set +a
DOCKER_GID="$(getent group docker | cut -d: -f3)"

install -d -m 0755 "$SIM"
rsync -a --delete --exclude '.env.pro' --exclude '.env.pre' "$HUB/apps/" "$SIM/apps/"
sed -i "s#ghcr.io/xabierscs-developer/#$REG/xabierscs-developer/#g" "$SIM"/apps/*/app.yaml
sed -i "s#EXECUTOR_REGISTRY: ghcr.io#EXECUTOR_REGISTRY: $REG#" "$SIM/apps/appadministration/compose.yaml"
# POST /environments/pre/activate solo arranca los despliegues PRE con `autostart: true`; en el catalogo de produccion
# libreria:pre lo tiene en false (activate seria un no-op), asi que la simulacion lo marca para poder ejercitar activate/deactivate.
sed -i '/^  pre:/,/^    autostart:/ s/autostart: false/autostart: true/' "$SIM/apps/libreria-punto-aparte/app.yaml"

cat > "$SIM/apps/appadministration/.env.pro" <<EOF
COMPOSE_PROJECT_NAME=appadministration
APPHUB_HOST_PATH=$SIM
ADMIN_ORIGIN=https://admin.int.localtest.me:8443
ADMIN_HTTP_PORT=8090
ADMIN_MIC_IMAGE=$ADMIN_MIC_IMAGE
ADMIN_SPA_IMAGE=$ADMIN_SPA_IMAGE
ADMIN_EXECUTOR_IMAGE=$ADMIN_EXECUTOR_IMAGE
DOCKER_SOCKET_PATH=/var/run/docker.sock
DOCKER_GID=$DOCKER_GID
PROMETHEUS_URL=http://prometheus:9090
EXECUTOR_URL=http://executor:8091
DATA_DIR=/srv/data
SECRETS_DIR=/srv/secrets
EOF
HOSTS="libreria.lab.localtest.me,libreria.pro.int.localtest.me:8443,libreria.pre.int.localtest.me:8443,libreria.pro.int.localtest.me,libreria.pre.int.localtest.me,localhost:8080,127.0.0.1:8080"
for e in pro pre; do
  port=8081; restart=unless-stopped; [[ $e == pre ]] && { port=8082; restart=no; }
  cat > "$SIM/apps/libreria-punto-aparte/.env.$e" <<EOF
ENV=$e
COMPOSE_PROJECT_NAME=libreria-$e
LIBRERIA_API_IMAGE=$LIBRERIA_API_IMAGE
LIBRERIA_SPA_IMAGE=$LIBRERIA_SPA_IMAGE
APP_BIND=127.0.0.1
APP_PORT=$port
EDGE_NETWORK=edge
DATA_DIR=/srv/data
SECRETS_DIR=/srv/secrets
RESTART_POLICY=$restart
PAPELERIA_ALLOWED_HOSTS=$HOSTS
EOF
done
# Metricas: file_sd de Prometheus (plantillas de produccion; PRE no se declara)
T=/srv/data/platform/prometheus-targets
install -m 0644 "$HUB/apps/appadministration/prometheus-target.example.yml" "$T/app-appadministration.yml"
install -m 0644 "$HUB/apps/libreria-punto-aparte/prometheus-target.example.yml" "$T/app-libreria.yml"
echo "[sim-hub] $SIM listo (imagenes $TAG)"
