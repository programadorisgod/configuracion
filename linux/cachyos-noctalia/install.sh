#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
if [[ "${1:-}" == "--dry-run" ]]; then DRY_RUN=1; fi

run() {
  if [[ "$DRY_RUN" -eq 1 ]]; then echo "[dry-run] $*"; else "$@"; fi
}

if [[ "$DRY_RUN" -eq 0 && -x "$ROOT/scripts/backup.sh" ]]; then
  "$ROOT/scripts/backup.sh" --phase "cachyos-noctalia" || true
fi

echo "==> Instalando entorno VA-API Haswell"
run mkdir -p "$HOME/.config/environment.d"
run install -m 0644 "$ROOT/env/10-vaapi.conf" "$HOME/.config/environment.d/10-vaapi.conf"

echo "==> Instalando reglas y atajos Hyprland Lua"
run mkdir -p "$HOME/.config/hypr/config"
run install -m 0644 "$ROOT/hypr/config/haswell.lua" "$HOME/.config/hypr/config/haswell.lua"
run install -m 0644 "$ROOT/hypr/config/inputs.lua" "$HOME/.config/hypr/config/inputs.lua"
run install -m 0644 "$ROOT/hypr/config/bindings-extra.lua" "$HOME/.config/hypr/config/bindings-extra.lua"
run install -m 0644 "$ROOT/hypr/config/windowrules-extra.lua" "$HOME/.config/hypr/config/windowrules-extra.lua"

# Asegurar que ~/.config/hypr/hyprland.lua cargue los módulos extra de forma idempotente
HYPR_MAIN="$HOME/.config/hypr/hyprland.lua"
if [[ -f "$HYPR_MAIN" ]]; then
  for mod in config.haswell config.bindings-extra config.windowrules-extra; do
    line="require(\"${mod}\")"
    if ! grep -qxF "$line" "$HYPR_MAIN"; then
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] append '$line' -> $HYPR_MAIN"
      else
        printf '\n%s\n' "$line" >> "$HYPR_MAIN"
      fi
    fi
  done
fi

echo "==> Instalando Noctalia config.toml (Opción C) y paleta opcional HydeBlue"
run mkdir -p "$HOME/.config/noctalia/palettes"
run install -m 0644 "$ROOT/noctalia/config.toml" "$HOME/.config/noctalia/config.toml"
run install -m 0644 "$ROOT/noctalia/palettes/HydeBlue.json" "$HOME/.config/noctalia/palettes/HydeBlue.json"

echo "==> Instalando scripts y timer diario de wallpaper"
run mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
run install -m 0755 "$ROOT/scripts/toggle-perf-mode.sh" "$HOME/.local/bin/toggle-perf-mode.sh"
run install -m 0644 "$ROOT/systemd/user/daily-wallpaper.service" "$HOME/.config/systemd/user/daily-wallpaper.service"
run install -m 0644 "$ROOT/systemd/user/daily-wallpaper.timer" "$HOME/.config/systemd/user/daily-wallpaper.timer"
run systemctl --user daemon-reload
run systemctl --user enable --now daily-wallpaper.timer

echo "Listo. Para el notch vivo, portapapeles Rust y router IA instala el repo público: programadorisgod/nux"
