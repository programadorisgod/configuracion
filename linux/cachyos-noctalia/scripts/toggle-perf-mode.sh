#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/nusa"
STATE_FILE="$STATE_DIR/perf-mode"
mkdir -p "$STATE_DIR"

CURRENT="$(cat "$STATE_FILE" 2>/dev/null || echo "balanced")"

if [[ "${1:-toggle}" == "balanced" || "${1:-toggle}" == "performance" ]]; then
  NEXT="$1"
else
  if [[ "$CURRENT" == "balanced" ]]; then
    NEXT="performance"
  else
    NEXT="balanced"
  fi
fi

echo "$NEXT" > "$STATE_FILE"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi

if command -v notify-send >/dev/null 2>&1; then
  if [[ "$NEXT" == "performance" ]]; then
    notify-send -a "Nusa" "Modo Rendimiento Haswell" "Blur, sombras y animaciones desactivadas (direct scanout = 1)."
  else
    notify-send -a "Nusa" "Modo Balanceado" "Animaciones activas, blur ligero (passes = 2) para HD 4600."
  fi
fi

echo "perf-mode=$NEXT"
