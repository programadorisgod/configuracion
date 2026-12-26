#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE="all"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --phase)
      PHASE="${2:?Falta el número de fase}"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    *)
      echo "Uso: $0 [--phase <1|2|3|4|all>] [--dry-run]" >&2
      exit 1
      ;;
  esac
done

chmod +x "$BASE_DIR/scripts/"*.sh

backup_phase() {
  local n="$1"
  if (( DRY_RUN )); then
    echo "[DRY-RUN] Ejecutaría $BASE_DIR/scripts/backup.sh --phase $n"
  else
    "$BASE_DIR/scripts/backup.sh" --phase "$n"
  fi
}

run_phase_1() {
  echo "==> [Fase 1] Backup obligatorio..."
  backup_phase 1

  echo "==> [Fase 1] Desplegando entorno Haswell (VA-API i965)..."
  mkdir -p "$HOME/.config/environment.d" "$HOME/.local/bin" "$HOME/.config/hypr/config" \
           "$HOME/.config/noctalia/palettes" "$HOME/.config/systemd/user" \
           "$HOME/Imágenes/Wallpapers"
  cp -f "$BASE_DIR/env/10-vaapi.conf" "$HOME/.config/environment.d/10-vaapi.conf"

  cp -f "$BASE_DIR/scripts/toggle-perf-mode.sh" "$HOME/.local/bin/toggle-perf-mode.sh"
  chmod +x "$HOME/.local/bin/toggle-perf-mode.sh"

  cp -f "$BASE_DIR/hypr/config/bindings-extra.lua" "$HOME/.config/hypr/config/bindings-extra.lua"
  cp -f "$BASE_DIR/hypr/config/windowrules-extra.lua" "$HOME/.config/hypr/config/windowrules-extra.lua"
  cp -f "$BASE_DIR/hypr/config/haswell.lua" "$HOME/.config/hypr/config/haswell.lua"

  if ! grep -q 'repeat_rate' "$HOME/.config/hypr/config/inputs.lua" 2>/dev/null; then
    python3 - "$HOME/.config/hypr/config/inputs.lua" << 'PY'
import sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    src = f.read()
needle = '        kb_layout = "latam",'
insert = (
    '        kb_layout = "latam",\n'
    '        kb_options = "compose:caps",\n'
    '        repeat_rate = 40,\n'
    '        repeat_delay = 250,\n'
    '        numlock_by_default = true,'
)
if needle in src and "repeat_rate" not in src:
    src = src.replace(needle, insert, 1)
    with open(p, "w", encoding="utf-8") as f:
        f.write(src)
PY
  fi

  for mod in "config.haswell" "config.bindings-extra" "config.windowrules-extra"; do
    if ! grep -q "require(\"${mod}\")" "$HOME/.config/hypr/hyprland.lua"; then
      echo "require(\"${mod}\")" >> "$HOME/.config/hypr/hyprland.lua"
    fi
  done

  if [[ -f "$HOME/.config/uwsm/env" ]]; then
    for kv in "LIBVA_DRIVER_NAME=i965" "VDPAU_DRIVER=va_gl" "MOZ_DRM_DEVICE=/dev/dri/renderD128"; do
      key="${kv%%=*}"
      if ! grep -q "^export ${key}=" "$HOME/.config/uwsm/env"; then
        echo "export ${kv}" >> "$HOME/.config/uwsm/env"
      fi
    done
  fi

  cp -f "$BASE_DIR/noctalia/palettes/HydeBlue.json" "$HOME/.config/noctalia/palettes/HydeBlue.json"

  SRC_WP="$BASE_DIR/../omarchy-hyde-blue/omarchy/themes/hyde-blue/backgrounds"
  if [[ -d "$SRC_WP" ]]; then
    cp -n "$SRC_WP/"* "$HOME/Imágenes/Wallpapers/" 2>/dev/null || true
  fi

  cp -f "$BASE_DIR/systemd/user/daily-wallpaper.service" "$HOME/.config/systemd/user/daily-wallpaper.service"
  cp -f "$BASE_DIR/systemd/user/daily-wallpaper.timer" "$HOME/.config/systemd/user/daily-wallpaper.timer"
  systemctl --user daemon-reload
  systemctl --user enable --now daily-wallpaper.timer
  hyprctl reload
}

run_phase_2() {
  echo "==> [Fase 2] Backup obligatorio..."
  backup_phase 2
  [[ -f "$HOME/.cargo/env" ]] && source "$HOME/.cargo/env"
  (cd "$BASE_DIR/rust-clipboard" && cargo test && cargo build --release)
  cp -f "$BASE_DIR/rust-clipboard/target/release/nusa-clip" "$HOME/.local/bin/nusa-clip"
  cp -f "$BASE_DIR/rust-clipboard/systemd/nusa-clipd.service" "$HOME/.config/systemd/user/nusa-clipd.service"
  systemctl --user daemon-reload
  systemctl --user enable --now nusa-clipd.service
}

run_phase_3() {
  echo "==> [Fase 3] Backup obligatorio..."
  backup_phase 3
  noctalia plugins lint "$BASE_DIR/noctalia-plugins/nusa-notch"
  noctalia msg plugins source add local path "$BASE_DIR/noctalia-plugins" || true
  noctalia msg plugins enable programadorisgod/nusa-notch || true
}

run_phase_4() {
  echo "==> [Fase 4] Backup obligatorio..."
  backup_phase 4
  mkdir -p "$HOME/.local/share/nusa-ai/models" "$HOME/.config/nusa-ai" "$HOME/.local/bin"
  if [[ ! -f "$HOME/.local/bin/cactus-engine" ]]; then
    curl -sL "https://huggingface.co/Cactus-Compute/cactus/resolve/main/releases/4.0.0/linux-x86_64/cactus" \
      -o "$HOME/.local/bin/cactus-engine"
    chmod +x "$HOME/.local/bin/cactus-engine"
  fi
  if [[ ! -f "$HOME/.local/share/nusa-ai/models/needle3.cact" ]]; then
    curl -sL "https://huggingface.co/Cactus-Compute/needle3/resolve/main/needle3.cact" \
      -o "$HOME/.local/share/nusa-ai/models/needle3.cact"
  fi
  [[ -f "$HOME/.cargo/env" ]] && source "$HOME/.cargo/env"
  (cd "$BASE_DIR/rust-ai-router" && cargo test && cargo build --release)
  cp -f "$BASE_DIR/rust-ai-router/target/release/nusa-ai-router" "$HOME/.local/bin/nusa-ai-router"
  cp -f "$BASE_DIR/rust-ai-router/tools.json" "$HOME/.config/nusa-ai/tools.json"
}

case "$PHASE" in
  1) run_phase_1 ;;
  2) run_phase_2 ;;
  3) run_phase_3 ;;
  4) run_phase_4 ;;
  all)
    run_phase_1
    run_phase_2
    run_phase_3
    run_phase_4
    ;;
  *)
    echo "Fase desconocida: $PHASE" >&2
    exit 1
    ;;
esac
