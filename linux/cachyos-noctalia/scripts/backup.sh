#!/usr/bin/env bash
set -euo pipefail

PHASE="manual"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase)
      PHASE="${2:?Falta el número de fase}"
      shift 2
      ;;
    *)
      echo "Uso: $0 [--phase <1|2|3|4|manual>]" >&2
      exit 1
      ;;
  esac
done

TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_ROOT="${XDG_DATA_HOME:-$HOME/.local/share}/nusa-backups"
DEST="$BACKUP_ROOT/fase-${PHASE}-${TS}"
mkdir -p "$DEST/files"

TARGETS=(
  "$HOME/.config/hypr"
  "$HOME/.config/noctalia"
  "$HOME/.config/uwsm"
  "$HOME/.config/environment.d"
  "$HOME/.config/systemd/user"
  "$HOME/.config/nusa-notch"
  "$HOME/.local/state/noctalia/settings.toml"
)

MANIFEST="$DEST/manifest.txt"
: > "$MANIFEST"

for src in "${TARGETS[@]}"; do
  if [[ -e "$src" ]]; then
    rel="${src#"$HOME"/}"
    mkdir -p "$DEST/files/$(dirname "$rel")"
    cp -a "$src" "$DEST/files/$rel"
    echo "$rel" >> "$MANIFEST"
  fi
done

# Generar y verificar checksums
(
  cd "$DEST/files"
  find . -type f -print0 | sort -z | xargs -0 -r sha256sum > "$DEST/SHA256SUMS"
)
if [[ -s "$DEST/SHA256SUMS" ]]; then
  (cd "$DEST/files" && sha256sum -c "$DEST/SHA256SUMS" > /dev/null)
fi

# Registrar estado activo de Noctalia y Hyprland
{
  echo "timestamp=$TS"
  echo "phase=$PHASE"
  echo "noctalia_scheme=$(noctalia msg color-scheme-get 2>/dev/null || echo 'unknown')"
  echo "hypr_configerrors=$(hyprctl configerrors 2>/dev/null | tr '\n' ' ' || echo 'unknown')"
} > "$DEST/state.info"

# Intentar snapshot Btrfs con Snapper sin bloquear si sudo requiere contraseña
SNAPPER_NOTE=""
if command -v snapper >/dev/null 2>&1; then
  if sudo -n snapper -c root create --description "pre-nusa-fase-${PHASE}-${TS}" 2>/dev/null; then
    SNAPPER_NOTE="Snapshot Snapper creado: pre-nusa-fase-${PHASE}-${TS}"
  else
    SNAPPER_NOTE="Snapper omitido (requiere sudo). Opcional: sudo snapper -c root create --description \"pre-nusa-fase-${PHASE}-${TS}\""
  fi
fi

echo "$DEST" > "$BACKUP_ROOT/LATEST"
echo "BACKUP_DIR=$DEST"
echo "CHECKED_FILES=$(wc -l < "$DEST/SHA256SUMS")"
[[ -n "$SNAPPER_NOTE" ]] && echo "$SNAPPER_NOTE"
