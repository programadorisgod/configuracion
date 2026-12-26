# Noctalia + Nusa Setup (CachyOS · Hyprland Lua)

Setup modular, reversible y ultraligero sobre **CachyOS + Hyprland 0.57.2 (Lua) + Noctalia Shell v5.8.0** para mantener tu diseño y tema actuales (`wallpaper m3-fruit-salad`) sin instalar bloatware ni sobrescribir configuraciones con `omarchy-on-cachyos`.

Incluye:
- **Barra minimalista** (solo `workspaces` · **Nusa Pill** · `tray` · cápsula `notificaciones/red/volumen` · `power`).
- **Nusa Notch (`programadorisgod/nusa-notch` v0.3.0)**: plugin nativo Luau (`plugin_api = 43`) con doble capa `[[layer]]` inmutable (`notch_pill` + `notch_expanded` de `644×238`), motion a 60 FPS (`0% CPU` en reposo) y 9 pestañas con datos reales.
- **Portapapeles en Rust (`nusa-clip`)**: daemon SQLite WAL con deduplicación SHA-256, búsqueda difusa (`nucleo-matcher`), soporte de imágenes y `~3.5–5.3 MB RSS`.
- **Router IA local-primero (`nusa-ai-router`)**: **Cactus Compute `Needle 3`** (~34 MB, `~205 tok/s` en Haswell AVX2) con escalado opcional a **Gemini BYOK** cifrado en Secret Service.
- **Backups automáticos con SHA-256** (`scripts/backup.sh` / `scripts/restore.sh`) antes de cada fase.

---

## Vista actual en `DP-1` (`1600×900`)

> Capturas recortadas a la barra superior y al notch expandido para no exponer ventanas ni chats personales en este repositorio público.

### Barra superior (Opción C minimalista, sin RAM ni duplicados)

![Barra superior en DP-1](docs/screenshots/bar_dp1.png)

- **Izquierda:** `workspaces` (cápsula).
- **Centro:** pill inmutable de Nusa (`0.25L · sáb 26 · 15:55`, o canción / Pomodoro / alerta temporal).
- **Derecha:** `tray` + cápsula `sys` (`notificaciones`, `red enp2s0`, `volumen`) + `session` (`power`).

### Nusa Notch v0.3.0 — Las 9 pestañas (`644×238` inmutable)

| Media & Letras (MPRIS + LRCLIB) | Calendario mensual + Google Calendar `.ics` |
| :---: | :---: |
| ![Media y letras](docs/screenshots/notch_media.png) | ![Calendario mensual](docs/screenshots/notch_calendar.png) |
| **Reloj / Pomodoro** (historial real 7 d) | **Agua & Termo** (ETA, countdown y alertas) |
| ![Pomodoro](docs/screenshots/notch_focus.png) | ![Agua y termo](docs/screenshots/notch_water.png) |
| **Todo** (`Pend. / Hechas`, `due_date`) | **Widgets** (`SYSTEM`: CPU/RAM/Disco/Red + `WATER`) |
| ![Todo](docs/screenshots/notch_todo.png) | ![Widgets](docs/screenshots/notch_widgets.png) |
| **Shelf & Clip** (Rust `nusa-clip` fuzzy) | **Ask, Translate & Smart OCR** (`Needle 3 → Gemini`) |
| ![Shelf y Clip](docs/screenshots/notch_shelf.png) | ![Ask y Translate](docs/screenshots/notch_ask.png) |

| Ajustes (`Agua · GCal · API Key · Notch`, cifrado en Secret Service) |
| :---: |
| ![Ajustes](docs/screenshots/notch_settings.png) |

---

## Arquitectura

```mermaid
flowchart LR
  Bar["Barra Noctalia (Opción C)"]
  Pill["notch_pill ([[layer]] inmutable)"]
  Exp["notch_expanded (644×238, 9 tabs)"]
  Svc["nusa-service (service.luau)"]
  Clip["nusa-clipd (Rust + SQLite WAL)"]
  AI["nusa-ai-router (Rust)"]
  Cact["Cactus Needle 3 (~34 MB local)"]
  Key["Secret Service (secret-tool)"]
  Gem["Gemini API (BYOK)"]
  GCal["Google Calendar .ics (privado)"]

  Bar --> Pill
  Pill -- "hover / clic" --> Svc
  Svc --> Exp
  Svc --> Clip
  Svc --> AI
  AI --> Cact
  Cact -- "baja confianza" --> Gem
  Key --> AI
  Key --> Svc
  Svc -- "curl -K - (stdin)" --> GCal
```

### Decisiones clave de diseño
- **Sin `omarchy-on-cachyos`**: no se añade el repo `[omarchy]` ni se reemplaza SDDM/wpa_supplicant ni el tema activo.
- **Doble `[[layer]]` inmutable**: redimensionar una sola capa en Hyprland causaba desalineación de origen (`x = 478` en `129×34`); separar `notch_pill` y `notch_expanded` garantiza **0 px de deriva** entre monitores (`DP-1` y `VGA-1`) y en las 9 pestañas.
- **Hover exit rápido y estable**: guardia `hyprctl cursorpos` (~6 ms cada 80 ms) contra bounds cacheados de `notch_expanded`, evitando cierres falsos al cambiar de tab y colapsando en `~400 ms` al salir (bloqueo opcional con `Pin` o `SUPER + N`).
- **Motion a 60 FPS sin consumo en reposo**: `onFrameTick` solo se activa durante transiciones (`ease-out cubic`) y se apaga al finalizar.
- **Widget `SYSTEM` completo**: reemplaza el antiguo `week` (ya redundante con la tab `Calendario`) e incluye `CPU °C`, `CPU %` (`/proc/stat`), `ACPI/GPU °C`, `load`, `RAM usada/total`, `Disco /` y tráfico de red en vivo (`↓/↑ KB/s`). Clic abre `btop` en `kitty`.

---

## Seguridad y privacidad

- **Cero secretos en texto plano ni en Git**:
  - `GEMINI_API_KEY` se guarda cifrada en **FreeDesktop Secret Service (`secret-tool` / `ksecretd`)** vía `nusa-ai-router secret set --file`.
  - La URL secreta `.ics` de **Google Calendar** se guarda cifrada bajo `service=nusa-notch key=google_calendar_ics_url` y se descarga con `curl -K -` vía stdin (nunca aparece en `argv` ni en `/proc/<pid>/cmdline`).
  - Los archivos temporales de entrada se sobrescriben con ceros antes de borrarse.
- **`.gitignore` estricto**: excluye `backups/`, `secrets.env`, `*.key`, `history.db*`, `blobs/`, `*.cact`, `water-history.json`, `cache/`, `target/` y `vendor/`.
- **Clip seguro**: `nusa-clip` ignora entradas con `x-kde-passwordManagerHint`.

---

## Atajos de teclado (`hypr/config/bindings-extra.lua`)

| Atajo | Acción |
| --- | --- |
| `SUPER + N` | Abrir / fijar / cerrar Nusa Notch |
| `SUPER + ALT + T` | Smart OCR de región → portapapeles (`tesseract`) |
| `SUPER + ALT + S` / `Print` | Captura de región → `swash` |
| `SUPER + ALT + Return` | Terminal flotante |
| `SUPER + O` | Fijar ventana (PiP) |
| `SUPER + SHIFT + P` | Alternar modo rendimiento Haswell (`balanced` ↔ `performance`) |

Launchers en Noctalia: `/clip` (búsqueda difusa en `nusa-clip`) y `/nusa` (comandos rápidos).

---

## Componentes y rutas

| Componente | Ruta en este repo | Destino / Servicio |
| --- | --- | --- |
| Plugin Noctalia v0.3.0 | `noctalia-plugins/nusa-notch/` | Fuente local en Noctalia (`programadorisgod/nusa-notch`) |
| Clipboard en Rust | `rust-clipboard/` | `~/.local/bin/nusa-clip` · `nusa-clipd.service` |
| AI Router en Rust | `rust-ai-router/` | `~/.local/bin/nusa-ai-router` + `cactus-engine` + `needle3.cact` |
| Config Hyprland Lua | `hypr/config/{haswell,bindings-extra,windowrules-extra}.lua` | `~/.config/hypr/config/` |
| VA-API Haswell | `env/10-vaapi.conf` | `~/.config/environment.d/10-vaapi.conf` |
| Paleta opcional | `noctalia/palettes/HydeBlue.json` | `~/.config/noctalia/palettes/` |
| Wallpaper diario | `systemd/user/daily-wallpaper.{service,timer}` | `~/.config/systemd/user/` |
| Backups / Restore | `scripts/{backup,restore,toggle-perf-mode}.sh` | `~/.local/share/nusa-backups/fase-<N>-*/` |

---

## Hardware y métricas reales medidas

Equipo de referencia: **Intel Core i5-4590S (Haswell 4C, AVX2/FMA)**, Intel HD 4600, **7.7 GiB RAM**, `DP-1` (`1600×900@60`) + `VGA-1` (`1280×1024@60`).

- `nusa-clip`: binario release `636 KB`, consumo en ejecución **`~3.5–5.3 MB RSS`**.
- `nusa-ai-router`: binario release `474 KB` + `cactus-engine` `1.6 MB` + `needle3.cact` `34 MB`.
- **Cactus `Needle 3` en Haswell**: **`205.4 tok/s`** decode, **`377.5 tok/s`** prefill, `79.0 MB` pico RAM.
- **Noctalia + `nusa-notch` v0.3.0**: `0 errors, 0 warnings` en `noctalia plugins lint`, `0 px` de deriva.

---

## Uso rápido y verificación

### Instalación por fases (siempre con backup automático)

```bash
cd linux/noctalia-nusa-setup
./install.sh --phase all --dry-run   # previsualizar
./install.sh --phase 1               # env VA-API, Hyprland, paleta opcional, timer wallpaper
./install.sh --phase 2               # compilar e iniciar nusa-clipd.service
./install.sh --phase 3               # registrar plugin nusa-notch en Noctalia
./install.sh --phase 4               # compilar nusa-ai-router
```

### Backups y rollback

```bash
./scripts/backup.sh --phase 12
./scripts/restore.sh ~/.local/share/nusa-backups/fase-11-20261226-154550
```

### Validación de salud

```bash
noctalia config validate ~/.config/noctalia/config.toml
noctalia plugins lint noctalia-plugins/nusa-notch
hyprctl configerrors
systemctl --user status nusa-clipd.service daily-wallpaper.timer
```

### Opcionales recomendados

1. **Google Calendar `.ics`:** abre **⚙ Ajustes → GCal** en Nusa, pega tu dirección secreta iCal (`.ics`), pulsa **Guardar** y **Sinc.**
2. **Gemini BYOK:** abre **⚙ Ajustes → API Key** en Nusa para guardar y probar tu clave cifrada en Secret Service.
3. **Auto-desbloqueo de KWallet al login:** `sudo pacman -S kwallet-pam`.
4. **Smart OCR (`SUPER + ALT + T`):** `sudo pacman -S tesseract tesseract-data-spa tesseract-data-eng`.
5. **Paleta alternativa opcional `HydeBlue`:**
   ```bash
   noctalia msg color-scheme-set custom HydeBlue
   # volver al tema actual:
   noctalia msg color-scheme-set wallpaper m3-fruit-salad
   ```
