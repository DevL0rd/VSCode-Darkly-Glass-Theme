#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
PATCHER="$ROOT_DIR/lib/patch-vscode.pl"
TEST_DIR=$(mktemp -d)
trap 'rm -r -- "$TEST_DIR"' EXIT

pristine="$TEST_DIR/pristine.js"
working="$TEST_DIR/working.js"
legacy="$TEST_DIR/legacy.js"
unsupported="$TEST_DIR/unsupported.js"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,void 0,Vt);this._win=new yn.BrowserWindow(Xe);n.setBackgroundColor(t.colorInfo.background)}' > "$pristine"
cp "$pristine" "$working"

perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-window*/' "$working"
rg -q -F '/*darkly-glass:transparent-backing*/' "$working"
rg -q -F '/*darkly-glass:transparent-workbench*/' "$working"
rg -q -F '.monaco-workbench{background-color:transparent!important}' "$working"
rg -q -F '.part.titlebar.inactive{background-color:var(--vscode-titleBar-inactiveBackground)!important}' "$working"
node --check "$working"

first_hash=$(sha256sum "$working")
perl "$PATCHER" --apply "$working" >/dev/null
second_hash=$(sha256sum "$working")
[[ "$first_hash" == "$second_hash" ]]

perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

cp "$pristine" "$working"
perl "$PATCHER" --apply "$working" >/dev/null
perl -0pi -e 's/,this\._win\.webContents\.on\("did-finish-load".*?\/\*darkly-glass:transparent-workbench\*\///s' "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-incomplete-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,{transparent:!0},Vt);this._win=new yn.BrowserWindow(Xe);n.setBackgroundColor("#00000000")}' > "$legacy"
perl "$PATCHER" --apply "$legacy" >/dev/null
[[ $(perl "$PATCHER" --status "$legacy") == *': patched' ]]
perl "$PATCHER" --remove "$legacy" >/dev/null
cmp "$pristine" "$legacy"

printf '%s\n' 'function unsupported(){return true}' > "$unsupported"
unsupported_hash=$(sha256sum "$unsupported")
if perl "$PATCHER" --apply "$unsupported" >/dev/null 2>&1; then
  echo "Unsupported source was unexpectedly accepted." >&2
  exit 1
fi
[[ "$unsupported_hash" == "$(sha256sum "$unsupported")" ]]
perl "$PATCHER" --apply --best-effort "$unsupported" >/dev/null 2>&1
[[ "$unsupported_hash" == "$(sha256sum "$unsupported")" ]]

echo "Patcher tests passed."
