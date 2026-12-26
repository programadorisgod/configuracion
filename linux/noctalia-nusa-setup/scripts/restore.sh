#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from)
      BACKUP_DIR="${2:?Falta ruta del backup}"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    *)
      echo "Uso: $0 --from <ruta-backup> [--dry-run]" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$BACKUP_DIR" || ! -d "$BACKUP_DIR/files" ]]; then
  echo "Error: backup inválido: $BACKUP_DIR" >&2
  exit 1
fi

if [[ -s "$BACKUP_DIR/SHA256SUMS" ]]; then
  (cd "$BACKUP_DIR/files" && sha256sum -c "$BACKUP_DIR/SHA256SUMS" >/dev/null)
  echo "Checksums verificados OK."
fi

while IFS= read -r rel; do
  [[ -z "$rel" ]] && continue
  src="$BACKUP_DIR/files/$rel"
  dst="$HOME/$rel"
  if (( DRY_RUN )); then
    echo "[DRY-RUN] Restauraría $src -> $dst"
  else
    mkdir -p "$(dirname "$dst")"
    if [[ -d "$src" ]]; then
      rm -rf "$dst"
      cp -a "$src" "$dst"
    else
      cp -a "$src" "$dst"
    fi
    echo "Restaurado: $dst"
  fi
done < "$BACKUP_DIR/manifest.txt"

if (( DRY_RUN == 0 )); then
  systemctl --user daemon-reload || true
  hyprctl reload >/dev/null 2>&1 || true
  noctalia msg config-reload >/dev/null 2>&1 || true
  echo "Rollback completado desde: $BACKUP_DIR"
fi
