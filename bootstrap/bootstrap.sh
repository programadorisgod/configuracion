#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Verificando dependencias base (git, ansible, python)"
if command -v pacman >/dev/null 2>&1; then
  missing=()
  for pkg in git ansible python; do
    pacman -Qi "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
  done
  if (( ${#missing[@]} > 0 )); then
    sudo pacman -S --needed --noconfirm "${missing[@]}"
  fi
fi

echo "==> Instalando colecciones de Ansible (ansible.posix, community.general)"
ansible-galaxy collection install ansible.posix community.general --upgrade >/dev/null

echo "==> Ejecutando playbook principal"
cd "$ROOT"
exec ansible-playbook site.yml --ask-become-pass "$@"
