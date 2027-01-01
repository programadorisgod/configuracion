# CachyOS + Hyprland (Lua) + Noctalia Shell

Dotfiles activos de sistema operativo para **CachyOS + Hyprland 0.57.2 (Lua) + Noctalia Shell v5.8.0** en hardware **Intel Haswell (i5-4590S / HD 4600, dual monitor `DP-1` + `VGA-1`)**.

Conserva el estilo y tema activo (`wallpaper m3-fruit-salad`) sin instalar bloatware de `omarchy-on-cachyos`.

> **App complementaria separada:** el notch vivo (`nux`), el daemon de portapapeles en Rust (`nux-clip`) y el router IA (`nux-ai-router` + Cactus `Needle 3`) viven en **`https://github.com/programadorisgod/nux`**.
>
> **Utilidades nativas del S.O.:** `hypr-displays` (configurador gráfico de monitores para Hyprland Lua) vive en **`https://github.com/programadorisgod/linux-apps`**.

---

## Estructura

```text
cachyos-noctalia/
├── env/10-vaapi.conf                   # VA-API Haswell (i965, VDPAU, MOZ_DRM_DEVICE)
├── hypr/
│   ├── hyprland.lua                    # Referencia de requires en Hyprland Lua
│   └── config/
│       ├── haswell.lua                 # Tuning GPU HD 4600
│       ├── inputs.lua                  # latam, compose:caps, repeat_rate 40, numlock
│       ├── bindings-extra.lua          # Atajos extra + integración con Nux
│       └── windowrules-extra.lua       # Flotantes híbridas + layer_rule para Nux
├── noctalia/
│   ├── config.toml                     # Barra minimalista Opción C (sin RAM ni duplicados)
│   └── palettes/HydeBlue.json          # Paleta opcional (#28b6f6)
├── systemd/user/
│   ├── daily-wallpaper.service
│   └── daily-wallpaper.timer           # Rotación diaria con noctalia msg wallpaper-next
├── scripts/
│   ├── backup.sh                       # Backup timestamped con SHA-256
│   ├── restore.sh                      # Rollback seguro
│   └── toggle-perf-mode.sh             # Alterna balanced ↔ performance (Haswell)
└── install.sh                          # Instalador idempotente (--dry-run soportado)
```

---

## Barra superior (`noctalia/config.toml` — Opción C)

- **Izquierda:** `workspaces`
- **Centro:** pill inmutable de **Nux** (`0.25L · sáb 26 · HH:MM`)
- **Derecha:** `tray` + cápsula `sys` (`notifications`, `network`, `volume`) + `session`

> `~/.local/state/noctalia/settings.toml` **no** se versiona porque contiene ajustes locales de lockscreen, ubicación e historial de tiempo de pantalla.

---

## Atajos extra (`hypr/config/bindings-extra.lua`)

| Atajo | Acción |
| --- | --- |
| `SUPER + N` | Abrir / fijar / cerrar **Nux** |
| `SUPER + ALT + T` | Smart OCR de región → portapapeles (`tesseract`) |
| `SUPER + ALT + S` / `Print` | Captura de región → `swash` |
| `SUPER + ALT + Return` | Terminal flotante |
| `SUPER + O` | Fijar ventana (PiP) |
| `SUPER + SHIFT + P` | Alternar modo rendimiento Haswell (`balanced` ↔ `performance`) |

---

## Uso rápido

```bash
chmod +x install.sh scripts/*.sh
./install.sh --dry-run
./install.sh
```

### Paleta opcional `HydeBlue`

```bash
noctalia msg color-scheme-set custom HydeBlue
# Volver al tema actual:
noctalia msg color-scheme-set wallpaper m3-fruit-salad
```

### Validación

```bash
noctalia config validate ~/.config/noctalia/config.toml
hyprctl configerrors
systemctl --user status daily-wallpaper.timer
```
