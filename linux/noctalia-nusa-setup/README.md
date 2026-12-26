# Noctalia + Nusa + Omarchy Selectivo (CachyOS / Intel Haswell)

Configuración modular que conserva **CachyOS + Hyprland 0.57 (Lua) + Noctalia v5.8.0** sin ejecutar `omarchy-on-cachyos`, portando únicamente lo útil de `omarchy-hyde-blue`, `haswell-optimization`, un portapapeles ultra-ligero en **Rust** (`nusa-clip`), tu propio **Nusa Notch** (Luau `plugin_api = 43`) y un router local de IA **Cactus Compute (`Needle 3`, ~35 MB)** con fallback a **Gemini**.

## Backups y Rollback (obligatorio en cada fase)

```bash
./scripts/backup.sh --phase 1
./scripts/restore.sh --dry-run --from "$(cat ~/.local/share/nusa-backups/LATEST)"
./scripts/restore.sh --from "$(cat ~/.local/share/nusa-backups/LATEST)"
```

## Fase 1 — Base Noctalia + Haswell + `HydeBlue` opcional

- `env/10-vaapi.conf` + `~/.config/uwsm/env`: `LIBVA_DRIVER_NAME=i965`, `VDPAU_DRIVER=va_gl`, `MOZ_DRM_DEVICE=/dev/dri/renderD128`.
- `hypr/config/haswell.lua`: modo `balanced` por defecto (`blur.passes = 2`, `direct_scanout = 1`) o `performance` (`SUPER + SHIFT + P`).
- `hypr/config/bindings-extra.lua`: `SUPER + ALT + Return` (terminal flotante), `SUPER + O` (PiP), `SUPER + SHIFT + P` (toggle Haswell).
- `hypr/config/windowrules-extra.lua`: reglas flotantes híbridas para Hyprland 0.57 Lua.
- `noctalia/palettes/HydeBlue.json`: esquema custom seleccionable sin pisar tu paleta actual:
  - Activar: `noctalia msg color-scheme-set custom HydeBlue`
  - Restaurar actual: `noctalia msg color-scheme-set wallpaper m3-fruit-salad`
- `systemd/user/daily-wallpaper.timer`: rotación diaria mediante `noctalia msg wallpaper-next`.

## Fase 2 — `nusa-clip` (Rust)
Daemon Wayland (`zwlr_data_control` / `ext-data-control`) + SQLite WAL + búsqueda difusa + socket UNIX.

## Fase 3 — `nusa-notch` (Noctalia Luau Plugin)
Isla/notch superior unificada: música + letras sincronizadas, Water Tracker, Pomodoro, Shelf, Smart OCR y clima MET Norway.

## Fase 4 — Nusa Pro + Cactus Compute (`Needle 3`)
Router local `nusa-ai-router` (Rust + `libcactus.a` `linux-x86_64`) con escalamiento híbrido hacia Gemini (BYOK), traductor, quick math/divisas, Google Calendar y Prayer times.
