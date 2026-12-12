#!/usr/bin/env bash
# Simulacion WSL2: publica en el registro local dos imagenes derivadas de la spa de libreria para probar releases por digest:
#   v2  = misma spa con otra etiqueta (digest distinto, funciona)     -> /srv/platform-sim-state/release-good.digest
#   bad = spa cuyo contenedor sale con error al arrancar (release defectuoso: el executor debe hacer rollback automatico)
#                                                                    -> /srv/platform-sim-state/release-bad.digest
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
NS=localhost:5000/xabierscs-developer; OUT=/srv/platform-sim-state
BASE="$(grep '^LIBRERIA_SPA_IMAGE=' "$OUT/images-sim-1.env" | cut -d= -f2)"
mk() { # nombre dockerfile-extra
  local name="$1"
  printf 'FROM %s\n%s\n' "$BASE" "$2" | docker build --network none -q -t "$NS/spa-libreriapuntoaparte:$name" - >/dev/null
  docker push -q "$NS/spa-libreriapuntoaparte:$name" >/dev/null
  docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$NS/spa-libreriapuntoaparte:$name" | grep "^$NS/spa-libreriapuntoaparte@" | head -1
}
mk v2 'LABEL sim.release="v2"' > "$OUT/release-good.digest"
mk bad 'CMD ["false"]' > "$OUT/release-bad.digest"
echo "good: $(cat "$OUT/release-good.digest")"; echo "bad:  $(cat "$OUT/release-bad.digest")"
