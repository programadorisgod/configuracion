# Bootstrap genérico (Shell + Ansible local)

Aprovisiona un entorno **CachyOS / Arch Linux** de forma idempotente y por `--tags`, **sin incluir secretos ni datos personales en este repositorio**.

## Uso rápido

```bash
cp host_vars/example.yml host_vars/local.yml
# edita host_vars/local.yml con tus paquetes, UUID de disco secundario y rutas
chmod +x bootstrap.sh
./bootstrap.sh -e @host_vars/local.yml
```

## Tags disponibles

| Tag | Qué hace |
| :--- | :--- |
| `base` | Instala paquetes `pacman` y `flatpak` (habilita Flathub si falta) |
| `storage` | Configura montajes persistentes en `/etc/fstab` (`nofail,x-systemd.automount`) y symlinks |
| `hardware` | Configura VA-API Haswell (`10-vaapi.conf`) y compila `csr8510-fix` DKMS si detecta USB `0a12:0001` |
| `dev` | Instala `fnm` + Node LTS y `rustup` si faltan |
| `shell` | Configura `zoxide`, `fnm` y `rustup` en `fish` (`conf.d/`), con guards en `zsh` y `bash` |
| `desktop` | Aplica `linux/cachyos-noctalia/install.sh` (Hyprland Lua, `latam`, Noctalia, timer wallpaper) |
| `nux` | Clona e instala `programadorisgod/nux` (`nux-clip`, `nux-ai-router`, plugin Noctalia) |
| `zen` | Restaura perfil ligero de Zen Browser (Flatpak) y ajusta automáticamente el hash `[Install...]` |
| `backup_sync` | Instala `~/.local/bin/backup-home.sh` y timer semanal `backup-home.timer` |

## Secretos (fuera de Git)

- Credenciales de Nux (`GEMINI_API_KEY`, URL `.ics` de Google Calendar) son **100 % opcionales** y se guardan en FreeDesktop Secret Service (`secret-tool`), nunca en Git.
- Genera una llave SSH por máquina y autentica con `gh auth login`.
