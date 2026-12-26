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

echo "==> Verificando colecciones de Ansible (ansible.posix, community.general)"
installed_cols="$(ansible-galaxy collection list 2>/dev/null || true)"
for col in ansible.posix community.general; do
  if ! grep -qE "^${col}[[:space:]]" <<<"$installed_cols"; then
    ansible-galaxy collection install "$col"
  fi
done

echo "==> Ejecutando playbook principal"
cd "$ROOT"
exec ansible-playbook site.yml --ask-become-pass "$@"
