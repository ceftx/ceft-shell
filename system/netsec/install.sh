#!/usr/bin/env bash
# Instala el panel de red (UFW, WireGuard, Tailscale). Lo llaman `ceft-shell net setup` y `ceft-shell system`.
#   sudo bash install.sh <usuario>
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
USER_NAME="${1:-${SUDO_USER:?pasá el usuario}}"
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN=/usr/local/bin/ceft-net

install -o root -g root -m 755 "$HERE/ceft-net" "$BIN"

# Solo este binario. El programa no abre un shell: valida cada argumento.
SUDOERS=/etc/sudoers.d/ceft-net
echo "$USER_NAME ALL=(root) NOPASSWD: $BIN" > "$SUDOERS.tmp"
chmod 440 "$SUDOERS.tmp"
visudo -cf "$SUDOERS.tmp" >/dev/null && mv "$SUDOERS.tmp" "$SUDOERS"

echo "ceft-net instalado para $USER_NAME"
