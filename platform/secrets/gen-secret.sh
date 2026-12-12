#!/usr/bin/env bash
# Genera un secreto aleatorio fuerte. Por defecto lo imprime por stdout (sin salto de linea final
# cuando se usa --out, para que sirva directo como Docker secret).
# Uso: gen-secret.sh [-n BYTES] [--hex|--b64|--alnum] [--out FICHERO]
set -euo pipefail

BYTES=32
FORMAT=alnum
OUT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -n) BYTES="${2:?}"; shift 2 ;;
    --hex) FORMAT=hex; shift ;;
    --b64) FORMAT=b64; shift ;;
    --alnum) FORMAT=alnum; shift ;;
    --out) OUT="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "opcion desconocida: $1" >&2; exit 2 ;;
  esac
done
[[ "$BYTES" =~ ^[0-9]+$ && "$BYTES" -ge 16 ]] || { echo "-n debe ser >= 16" >&2; exit 2; }

gen() {
  case "$FORMAT" in
    hex) head -c "$BYTES" /dev/urandom | od -An -vtx1 | tr -d ' \n' ;;
    b64) head -c "$BYTES" /dev/urandom | base64 -w0 ;;
    alnum)
      # Sin caracteres ambiguos de shell/URL: valido en .env y URLs
      local out=""
      while [[ ${#out} -lt $BYTES ]]; do
        out+="$(head -c "$((BYTES * 2))" /dev/urandom | tr -dc 'A-Za-z0-9' || true)"
      done
      printf '%s' "${out:0:$BYTES}"
      ;;
  esac
}

if [[ -n "$OUT" ]]; then
  [[ ! -e "$OUT" ]] || { echo "$OUT ya existe; no se sobrescribe" >&2; exit 1; }
  umask 077
  gen > "$OUT"
  chmod 0400 "$OUT"
  echo "Escrito $OUT" >&2
else
  gen
  echo
fi
