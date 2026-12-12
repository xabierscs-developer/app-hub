#!/usr/bin/env bash
# Escaneo semanal con Trivy (contenedor) de las imagenes en uso. Escribe informe y metrica.
set -euo pipefail

OUT_DIR=/srv/data/platform/trivy
TEXTFILE_DIR=/srv/data/platform/textfile
SEVERITY="${TRIVY_SEVERITY:-HIGH,CRITICAL}"
TRIVY_IMAGE="${TRIVY_IMAGE:-ghcr.io/aquasecurity/trivy:0.58.2}"
mkdir -p "$OUT_DIR" "$OUT_DIR/cache"

stamp="$(date +%Y%m%d-%H%M%S)"
report="$OUT_DIR/report-$stamp.txt"
total=0
: > "$report"

mapfile -t images < <(docker ps --format '{{.Image}}' | sort -u)
for img in "${images[@]}"; do
  echo "=== $img" >> "$report"
  json="$(docker run --rm -v /var/run/docker.sock:/var/run/docker.sock:ro -v "$OUT_DIR/cache:/root/.cache" \
    "$TRIVY_IMAGE" image --quiet --severity "$SEVERITY" --ignore-unfixed --format json "$img" 2>>"$report" || true)"
  n="$(jq '[.Results[]?.Vulnerabilities[]?] | length' <<<"$json" 2>/dev/null || echo 0)"
  echo "vulnerabilidades ($SEVERITY): $n" >> "$report"
  total=$((total + n))
done

find "$OUT_DIR" -name 'report-*.txt' -mtime +60 -delete
if [[ -d "$TEXTFILE_DIR" ]]; then
  tmp="$(mktemp "$TEXTFILE_DIR/.trivy.XXXXXX")"
  {
    echo "# TYPE trivy_scan_last_timestamp gauge"
    echo "trivy_scan_last_timestamp $(date +%s)"
    echo "# TYPE trivy_scan_vulnerabilities gauge"
    echo "trivy_scan_vulnerabilities $total"
  } > "$tmp"
  chmod 0644 "$tmp"
  mv "$tmp" "$TEXTFILE_DIR/trivy.prom"
fi
echo "Informe: $report (total $total)"
