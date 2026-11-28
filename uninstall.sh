#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/vscode-darkly-glass
SETTINGS_FILE=${CODE_USER_SETTINGS:-${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json}
SYSTEM_DIR=${DARKLY_GLASS_SYSTEM_DIR:-/usr/local/lib/vscode-darkly-glass}
SYSTEM_PATCHER=$SYSTEM_DIR/patch-vscode
PACMAN_HOOK=${DARKLY_GLASS_PACMAN_HOOK:-/etc/pacman.d/hooks/95-vscode-darkly-glass.hook}
EXTENSION_ID=devl0rd.darkly-glass

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  echo "Run this uninstaller as your normal desktop user, not as root." >&2
  exit 2
fi

for command_name in code perl python3 sudo; do
  if ! command -v "$command_name" >/dev/null; then
    echo "Required command is missing: $command_name" >&2
    exit 2
  fi
done

echo "Removing the Electron transparency patch..."
patch_targets=(--all)
if [[ -n ${DARKLY_GLASS_MAIN_JS:-} ]]; then
  patch_targets=("$DARKLY_GLASS_MAIN_JS")
fi
if [[ -x "$SYSTEM_PATCHER" ]]; then
  sudo "$SYSTEM_PATCHER" --remove "${patch_targets[@]}"
else
  sudo perl "$ROOT_DIR/lib/patch-vscode.pl" --remove "${patch_targets[@]}"
fi

echo "Removing the pacman hook and system patcher..."
if [[ -e "$PACMAN_HOOK" ]]; then
  sudo unlink "$PACMAN_HOOK"
fi
if [[ -e "$SYSTEM_PATCHER" ]]; then
  sudo unlink "$SYSTEM_PATCHER"
fi
for system_file in "$SYSTEM_DIR/reapply-after-update" "$SYSTEM_DIR/owner" "$SYSTEM_DIR/update.log"; do
  if [[ -e "$system_file" ]]; then
    sudo unlink "$system_file"
  fi
done
sudo rmdir "$SYSTEM_DIR" 2>/dev/null || true

echo "Restoring VS Code settings..."
python3 "$ROOT_DIR/lib/manage-settings.py" uninstall \
  --settings "$SETTINGS_FILE" \
  --state "$STATE_DIR/settings-state.json"

echo "Restoring KDE blur settings..."
"$ROOT_DIR/lib/manage-kwin.sh" uninstall "$STATE_DIR"

echo "Uninstalling the Darkly Glass VS Code extension..."
code --uninstall-extension "$EXTENSION_ID" || true

extensions_root="$HOME/.vscode/extensions"
if [[ -d "$extensions_root" ]]; then
  while IFS= read -r extension_directory; do
    [[ "$extension_directory" == "$extensions_root"/devl0rd.darkly-glass-* ]] || continue
    rm -r -- "$extension_directory"
  done < <(find "$extensions_root" -mindepth 1 -maxdepth 1 -type d -name 'devl0rd.darkly-glass-*' -print)
fi

if [[ -d "$STATE_DIR" && "$STATE_DIR" == "${XDG_STATE_HOME:-$HOME/.local/state}/vscode-darkly-glass" ]]; then
  rm -r -- "$STATE_DIR"
fi

echo
echo "Darkly Glass is uninstalled."
echo "Fully quit every VS Code process and reopen it to restore an opaque native window."
