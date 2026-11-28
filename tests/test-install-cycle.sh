#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TEST_DIR=$(mktemp -d)
trap 'rm -r -- "$TEST_DIR"' EXIT

mkdir -p \
  "$TEST_DIR/bin" \
  "$TEST_DIR/home/.config/Code/User" \
  "$TEST_DIR/app/out" \
  "$TEST_DIR/system" \
  "$TEST_DIR/hooks"

printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >> "$MOCK_CODE_LOG"' 'exit 0' > "$TEST_DIR/bin/code"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$TEST_DIR/bin/qdbus6"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [[ ${1:-} == install ]]; then' \
  '  shift' \
  '  filtered=()' \
  '  while (($#)); do' \
  '    case "$1" in' \
  '      -o|-g) shift 2 ;;' \
  '      *) filtered+=("$1"); shift ;;' \
  '    esac' \
  '  done' \
  '  exec /usr/bin/install "${filtered[@]}"' \
  'fi' \
  'exec "$@"' > "$TEST_DIR/bin/sudo"
chmod +x "$TEST_DIR/bin/code" "$TEST_DIR/bin/qdbus6" "$TEST_DIR/bin/sudo"

printf '%s\n' '{"checksums":{}}' > "$TEST_DIR/app/product.json"
printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,void 0,Vt);this._win=new yn.BrowserWindow(Xe);n.setBackgroundColor(t.colorInfo.background)}' > "$TEST_DIR/app/out/main.js"
cp "$TEST_DIR/app/out/main.js" "$TEST_DIR/pristine-main.js"
printf '%s\n' '{"editor.fontSize":14,"workbench.colorTheme":"Old Theme"}' > "$TEST_DIR/home/.config/Code/User/settings.json"

export HOME="$TEST_DIR/home"
export XDG_CONFIG_HOME="$TEST_DIR/home/.config"
export XDG_STATE_HOME="$TEST_DIR/home/.local/state"
export PATH="$TEST_DIR/bin:$PATH"
export MOCK_CODE_LOG="$TEST_DIR/code.log"
export CODE_USER_SETTINGS="$TEST_DIR/home/.config/Code/User/settings.json"
export DARKLY_GLASS_SYSTEM_DIR="$TEST_DIR/system/vscode-darkly-glass"
export DARKLY_GLASS_PACMAN_HOOK="$TEST_DIR/hooks/95-vscode-darkly-glass.hook"
export DARKLY_GLASS_APP_ROOT="$TEST_DIR/app"
export DARKLY_GLASS_MAIN_JS="$TEST_DIR/app/out/main.js"

"$ROOT_DIR/install.sh" >/dev/null

[[ $(perl "$ROOT_DIR/lib/patch-vscode.pl" --status "$TEST_DIR/app/out/main.js") == *': patched' ]]
[[ -x "$TEST_DIR/system/vscode-darkly-glass/patch-vscode" ]]
[[ -f "$TEST_DIR/hooks/95-vscode-darkly-glass.hook" ]]
[[ -x "$TEST_DIR/system/vscode-darkly-glass/reapply-after-update" ]]
[[ $(<"$TEST_DIR/system/vscode-darkly-glass/owner") == "$(id -un)"$'\n'"$ROOT_DIR" ]]
node --check "$TEST_DIR/app/out/main.js"
python3 - "$CODE_USER_SETTINGS" <<'PY'
import json
import sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
assert data["workbench.colorTheme"] == "Darkly Glass"
assert data["window.controlsStyle"] == "custom"
PY
rg -q -- '--install-extension .*darkly-glass-1.0.0.vsix --force' "$MOCK_CODE_LOG"

"$ROOT_DIR/uninstall.sh" >/dev/null

cmp "$TEST_DIR/pristine-main.js" "$TEST_DIR/app/out/main.js"
[[ ! -e "$TEST_DIR/system/vscode-darkly-glass/patch-vscode" ]]
[[ ! -e "$TEST_DIR/hooks/95-vscode-darkly-glass.hook" ]]
[[ ! -e "$TEST_DIR/system/vscode-darkly-glass" ]]
[[ ! -e "$XDG_STATE_HOME/vscode-darkly-glass" ]]
python3 - "$CODE_USER_SETTINGS" <<'PY'
import json
import sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
assert data["workbench.colorTheme"] == "Old Theme"
assert "window.controlsStyle" not in data
PY
rg -q -- '--uninstall-extension devl0rd.darkly-glass' "$MOCK_CODE_LOG"

echo "Installer cycle test passed."
