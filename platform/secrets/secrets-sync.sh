#!/usr/bin/env bash
# Descifra el repo de secretos (SOPS + age) a /srv/secrets/<env>/<app>/ con permisos 0400.
#
# Estructura esperada del repo de secretos (privado, app-hub-secrets):
#   <env>/<app>/<nombre>.sops.yaml    YAML plano clave: valor  -> un fichero por clave
#   <env>/<app>/env.sops.env          dotenv cifrado           -> <dest>/.env
#   <env>/<app>/.owner                (opcional, en claro) "uid:gid" propietario de los ficheros
#   <env>/<app>/.mode                 (opcional, en claro) modo octal de los ficheros (defecto 0400; p. ej. 0440 con grupo compartido)
#   <env>/<app>/.owner.<clave>        (opcional) propietario de UN fichero (sobrescribe .owner); igual .mode.<clave>
#   <env>/_/                          (especial) sus ficheros van directos a <dest>/<env>/ (platform: /srv/secrets/platform/<clave>)
# env = pro | pre | platform
#
# Uso: secrets-sync.sh --src DIR_REPO_SECRETOS [--dest /srv/secrets] [--env pro|pre|platform] [--app NOMBRE]
# Requiere: sops, jq y la clave age en SOPS_AGE_KEY_FILE (por defecto /root/.config/sops/age/keys.txt).
set -euo pipefail

SRC=""
DEST=/srv/secrets
ONLY_ENV=""
ONLY_APP=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --src) SRC="${2:?}"; shift 2 ;;
    --dest) DEST="${2:?}"; shift 2 ;;
    --env) ONLY_ENV="${2:?}"; shift 2 ;;
    --app) ONLY_APP="${2:?}"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "opcion desconocida: $1" >&2; exit 2 ;;
  esac
done

[[ -d "$SRC" ]] || { echo "--src no es un directorio" >&2; exit 2; }
command -v sops >/dev/null || { echo "falta sops" >&2; exit 1; }
command -v jq >/dev/null || { echo "falta jq" >&2; exit 1; }
export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-/root/.config/sops/age/keys.txt}"
[[ -r "$SOPS_AGE_KEY_FILE" ]] || { echo "no se lee la clave age: $SOPS_AGE_KEY_FILE" >&2; exit 1; }

umask 077
install -d -m 0700 "$DEST"

write_secret() { # destino propietario modo  (contenido por stdin)
  local target="$1" owner="$2" mode="$3" tmp
  tmp="$(mktemp "$(dirname "$target")/.tmp.XXXXXX")"
  cat > "$tmp"
  chown "$owner" "$tmp"
  chmod "$mode" "$tmp"
  mv -f "$tmp" "$target"
}

count=0
for envdir in "$SRC"/pro "$SRC"/pre "$SRC"/platform; do
  [[ -d "$envdir" ]] || continue
  env_name="$(basename "$envdir")"
  [[ -z "$ONLY_ENV" || "$ONLY_ENV" == "$env_name" ]] || continue
  install -d -m 0700 "$DEST/$env_name"
  for appdir in "$envdir"/*/; do
    [[ -d "$appdir" ]] || continue
    app="$(basename "$appdir")"
    [[ -z "$ONLY_APP" || "$ONLY_APP" == "$app" ]] || continue
    out="$DEST/$env_name/$app"
    [[ "$app" == "_" ]] && out="$DEST/$env_name"   # directorio especial: ficheros planos en /srv/secrets/<env>/ (p. ej. platform)
    owner="root:root"
    [[ -r "$appdir/.owner" ]] && owner="$(tr -d '[:space:]' < "$appdir/.owner")"
    [[ "$owner" =~ ^[0-9a-z_-]+:[0-9a-z_-]+$ ]] || { echo "propietario invalido en $appdir/.owner" >&2; exit 1; }
    mode=0400
    [[ -r "$appdir/.mode" ]] && mode="$(tr -d '[:space:]' < "$appdir/.mode")"
    [[ "$mode" =~ ^[0-7]{3,4}$ ]] || { echo "modo invalido en $appdir/.mode" >&2; exit 1; }
    install -d -m 0700 "$out"
    keep=()

    for f in "$appdir"/*.sops.yaml; do
      [[ -e "$f" ]] || continue
      while IFS= read -r key; do
        [[ "$key" =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "nombre de clave invalido '$key' en $f" >&2; exit 1; }
        key_owner="$owner"; key_mode="$mode"
        [[ -r "$appdir/.owner.$key" ]] && key_owner="$(tr -d '[:space:]' < "$appdir/.owner.$key")"
        [[ -r "$appdir/.mode.$key" ]] && key_mode="$(tr -d '[:space:]' < "$appdir/.mode.$key")"
        [[ "$key_owner" =~ ^[0-9a-z_-]+:[0-9a-z_-]+$ && "$key_mode" =~ ^[0-7]{3,4}$ ]] || { echo "propietario/modo invalido para $key" >&2; exit 1; }
        sops -d --output-type json "$f" | jq -j --arg k "$key" '.[$k] | if type=="string" then . else tostring end' \
          | write_secret "$out/$key" "$key_owner" "$key_mode"
        keep+=("$key")
        count=$((count + 1))
      done < <(sops -d --output-type json "$f" | jq -r 'keys[] | select(. != "sops")')
    done

    if [[ -e "$appdir/env.sops.env" ]]; then
      sops -d --input-type dotenv --output-type dotenv "$appdir/env.sops.env" | write_secret "$out/.env" "$owner" "$mode"
      keep+=(".env")
      count=$((count + 1))
    fi

    # Elimina ficheros ya no declarados (revocacion efectiva)
    while IFS= read -r -d '' existing; do
      name="$(basename "$existing")"
      found=0
      for k in "${keep[@]}"; do [[ "$k" == "$name" ]] && found=1 && break; done
      [[ $found -eq 1 ]] || { rm -f "$existing"; echo "eliminado obsoleto: $existing"; }
    done < <(find "$out" -maxdepth 1 -type f -print0)
    echo "[secrets-sync] $env_name/$app OK"
  done
done
echo "[secrets-sync] $count secretos escritos en $DEST"
