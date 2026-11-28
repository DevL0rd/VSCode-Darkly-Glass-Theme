#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/vscode-darkly-glass
SETTINGS_FILE=${CODE_USER_SETTINGS:-${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json}
VSIX="$ROOT_DIR/dist/darkly-glass-1.0.0.vsix"
SYSTEM_DIR=${DARKLY_GLASS_SYSTEM_DIR:-/usr/local/lib/vscode-darkly-glass}
SYSTEM_PATCHER=$SYSTEM_DIR/patch-vscode
PACMAN_HOOK=${DARKLY_GLASS_PACMAN_HOOK:-/etc/pacman.d/hooks/95-vscode-darkly-glass.hook}
APP_ROOT=${DARKLY_GLASS_APP_ROOT:-/usr/share/code/resources/app}
EXTENSION_ID=devl0rd.darkly-glass

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  echo "Run this installer as your normal desktop user, not as root." >&2
  exit 2
fi

for command_name in code perl python3 sudo jq openssl; do
  if ! command -v "$command_name" >/dev/null; then
    echo "Required command is missing: $command_name" >&2
    exit 2
  fi
done

if [[ ! -f "$VSIX" ]]; then
  echo "Bundled VSIX is missing: $VSIX" >&2
  echo "Run ./scripts/build-vsix.sh from a development checkout." >&2
  exit 2
fi

legacy_adopt=()
if [[ -d "$HOME/.vscode/extensions/devl0rd.darkly-glass-0.0.1" && ! -f "$STATE_DIR/settings-state.json" ]]; then
  legacy_adopt=(--adopt-legacy)
fi

echo "Verifying checksum-protected VS Code files..."
"$ROOT_DIR/lib/verify-vscode-integrity.sh" "$APP_ROOT"

mkdir -p "$STATE_DIR"

echo "Installing the Darkly Glass VS Code theme..."
code --install-extension "$VSIX" --force

echo "Configuring VS Code theme and custom window controls..."
python3 "$ROOT_DIR/lib/manage-settings.py" install \
  --settings "$SETTINGS_FILE" \
  --state "$STATE_DIR/settings-state.json" \
  "${legacy_adopt[@]}"

echo "Configuring KDE blur matching when available..."
"$ROOT_DIR/lib/manage-kwin.sh" install "$STATE_DIR"

echo "Installing the persistent system patcher and pacman hook..."
sudo install -d -o root -g root -m 755 "$SYSTEM_DIR" "$(dirname -- "$PACMAN_HOOK")"
sudo install -o root -g root -m 755 "$ROOT_DIR/lib/patch-vscode.pl" "$SYSTEM_PATCHER"
sudo install -o root -g root -m 755 "$ROOT_DIR/packaging/reapply-after-update" "$SYSTEM_DIR/reapply-after-update"
printf '%s\n%s\n' "$(id -un)" "$ROOT_DIR" | sudo install -o root -g root -m 644 /dev/stdin "$SYSTEM_DIR/owner"
sudo install -o root -g root -m 644 "$ROOT_DIR/packaging/95-vscode-darkly-glass.hook" "$PACMAN_HOOK"

echo "Applying the Electron transparency patch..."
patch_targets=(--all)
if [[ -n ${DARKLY_GLASS_MAIN_JS:-} ]]; then
  patch_targets=("$DARKLY_GLASS_MAIN_JS")
fi
sudo "$SYSTEM_PATCHER" --apply "${patch_targets[@]}"

echo
echo "Darkly Glass is installed."
echo "Fully quit every VS Code process and reopen it to create a transparent window."
