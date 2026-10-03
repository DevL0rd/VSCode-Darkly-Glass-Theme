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
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
rg -q -F '.monaco-workbench{background-color:var(--vscode-editor-background)!important}' "$working"
rg -q -F '.monaco-workbench>.monaco-grid-view{background-color:transparent!important}' "$working"
rg -q -F '.monaco-workbench .part.titlebar{background-color:transparent!important}' "$working"
rg -q -F '.monaco-workbench>.monaco-grid-view .part.editor{background-color:transparent!important}' "$working"
rg -q -F '.part.editor>.content{background-color:transparent!important}' "$working"
rg -q -F '.part.editor .editor-group-container>.editor-container{background-color:transparent!important}' "$working"
rg -q -F '.part.editor .monaco-editor-background{background-color:transparent!important}' "$working"
rg -q -F '.part.editor .monaco-list-rows{background-color:transparent!important}' "$working"
rg -q -F '.monaco-workbench .monaco-tree-sticky-container{background-color:transparent!important}' "$working"
if rg -q -F '.monaco-workbench{background-color:transparent!important}' "$working"; then
  echo "Outdated transparent workbench base remains in the current patch." >&2
  exit 1
fi
node --check "$working"

first_hash=$(sha256sum "$working")
perl "$PATCHER" --apply "$working" >/dev/null
second_hash=$(sha256sum "$working")
[[ "$first_hash" == "$second_hash" ]]

perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,{transparent:!0}/*darkly-glass:transparent-window*/,Vt);this._win=new yn.BrowserWindow(Xe),this._win.webContents.on("did-finish-load",()=>{this._win&&!this._win.isDestroyed()&&this._win.webContents.insertCSS(".monaco-workbench{background-color:transparent!important}.monaco-workbench .part.titlebar{background-color:var(--vscode-titleBar-activeBackground)!important}.monaco-workbench .part.titlebar.inactive{background-color:var(--vscode-titleBar-inactiveBackground)!important}.monaco-workbench .part.editor .editor-group-container>.editor-container{background-color:transparent!important}.monaco-workbench .part.editor .monaco-editor{background-color:transparent!important}.monaco-workbench .part.editor .monaco-editor-background{background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-pane-view .pane{background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-pane-view .pane>.pane-header:not(:hover){background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-list{background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-tree-sticky-container{background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-tree-sticky-container .monaco-tree-sticky-row.monaco-list-row:not(:hover){background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-list-rows{background-color:transparent!important}.monaco-workbench.floating-panels,.monaco-workbench.floating-panels>.monaco-grid-view{background-color:transparent!important}",{cssOrigin:"user"}).catch(()=>{})})/*darkly-glass:transparent-workbench-v5*/;n.setBackgroundColor((t.colorInfo.background,"#00000000"/*darkly-glass:transparent-backing*/))}' > "$TEST_DIR/outdated-v5.js"

cp "$TEST_DIR/outdated-v5.js" "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-outdated-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
if rg -q -F '/*darkly-glass:transparent-workbench-v5*/' "$working"; then
  echo "V5 workbench patch marker remains after migration." >&2
  exit 1
fi
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"
cp "$TEST_DIR/outdated-v5.js" "$working"
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

cp "$TEST_DIR/outdated-v5.js" "$working"
perl -0pi -e 's/\.monaco-workbench\.floating-panels,\.monaco-workbench\.floating-panels>\.monaco-grid-view\{background-color:transparent!important\}//; s/transparent-workbench-v5/transparent-workbench-v4/' "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-outdated-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

cp "$TEST_DIR/outdated-v5.js" "$working"
perl -0pi -e 's/\.monaco-workbench\.floating-panels,\.monaco-workbench\.floating-panels>\.monaco-grid-view\{background-color:transparent!important\}//; s/\.monaco-workbench \.part\.sidebar \.monaco-list-rows\{background-color:transparent!important\}//; s/transparent-workbench-v5/transparent-workbench-v3/' "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-outdated-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

cp "$pristine" "$working"
perl "$PATCHER" --apply "$working" >/dev/null
perl -0pi -e 's/,this\._win\.webContents\.on\("did-finish-load".*?\/\*darkly-glass:transparent-workbench-v6\*\///s' "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-incomplete-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,{transparent:!0}/*darkly-glass:transparent-window*/,Vt);this._win=new yn.BrowserWindow(Xe),this._win.webContents.on("did-finish-load",()=>{this._win&&!this._win.isDestroyed()&&this._win.webContents.insertCSS(".monaco-workbench{background-color:transparent!important}.monaco-workbench .part.titlebar{background-color:var(--vscode-titleBar-activeBackground)!important}.monaco-workbench .part.titlebar.inactive{background-color:var(--vscode-titleBar-inactiveBackground)!important}",{cssOrigin:"user"}).catch(()=>{})})/*darkly-glass:transparent-workbench*/;n.setBackgroundColor((t.colorInfo.background,"#00000000"/*darkly-glass:transparent-backing*/))}' > "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-outdated-patched' ]]
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
if rg -q -F '/*darkly-glass:transparent-workbench*/' "$working"; then
  echo "Outdated workbench patch marker remains after migration." >&2
  exit 1
fi
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,{transparent:!0}/*darkly-glass:transparent-window*/,Vt);this._win=new yn.BrowserWindow(Xe),this._win.webContents.on("did-finish-load",()=>{this._win&&!this._win.isDestroyed()&&this._win.webContents.insertCSS(".monaco-workbench{background-color:transparent!important}.monaco-workbench .part.titlebar{background-color:var(--vscode-titleBar-activeBackground)!important}.monaco-workbench .part.titlebar.inactive{background-color:var(--vscode-titleBar-inactiveBackground)!important}.monaco-workbench .part.editor .monaco-editor{background-color:transparent!important}.monaco-workbench .part.editor .monaco-editor-background{background-color:transparent!important}.monaco-workbench.style-override .monaco-pane-view .pane{background-color:transparent!important}.monaco-workbench.style-override .monaco-pane-view .pane>.pane-header:not(:hover){background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-tree-sticky-container{background-color:transparent!important}.monaco-workbench .part.sidebar .monaco-tree-sticky-container .monaco-tree-sticky-row.monaco-list-row:not(:hover){background-color:transparent!important}",{cssOrigin:"user"}).catch(()=>{})})/*darkly-glass:transparent-workbench-v2*/;n.setBackgroundColor((t.colorInfo.background,"#00000000"/*darkly-glass:transparent-backing*/))}' > "$working"
[[ $(perl "$PATCHER" --status "$working") == *': workbench-outdated-patched' ]]
cp "$working" "$TEST_DIR/outdated-v2.js"
perl "$PATCHER" --apply "$working" >/dev/null
[[ $(perl "$PATCHER" --status "$working") == *': patched' ]]
rg -q -F '/*darkly-glass:transparent-workbench-v6*/' "$working"
if rg -q -F '/*darkly-glass:transparent-workbench-v2*/' "$working"; then
  echo "V2 workbench patch marker remains after migration." >&2
  exit 1
fi
perl "$PATCHER" --remove "$working" >/dev/null
cmp "$pristine" "$working"
perl "$PATCHER" --remove "$TEST_DIR/outdated-v2.js" >/dev/null
cmp "$pristine" "$TEST_DIR/outdated-v2.js"

printf '%s\n' 'function create(){let Xe=ie.invokeFunction(Tl,this.windowState,{transparent:!0},Vt);this._win=new yn.BrowserWindow(Xe);n.setBackgroundColor("#00000000")}' > "$legacy"
perl "$PATCHER" --apply "$legacy" >/dev/null
[[ $(perl "$PATCHER" --status "$legacy") == *': patched' ]]
perl "$PATCHER" --remove "$legacy" >/dev/null
cmp "$pristine" "$legacy"

split_out="$TEST_DIR/split/out"
mkdir -p "$split_out"
printf '%s\n' 'import("./mainImpl.js")' > "$split_out/main.js"
cp "$split_out/main.js" "$TEST_DIR/split-main.js"
cp "$pristine" "$split_out/mainImpl.js"
[[ $(perl "$PATCHER" --status "$split_out/main.js") == "$split_out/mainImpl.js: unpatched" ]]
perl "$PATCHER" --apply "$split_out/main.js" >/dev/null
[[ $(perl "$PATCHER" --status "$split_out/main.js") == "$split_out/mainImpl.js: patched" ]]
cmp "$TEST_DIR/split-main.js" "$split_out/main.js"
perl "$PATCHER" --remove "$split_out/main.js" >/dev/null
cmp "$pristine" "$split_out/mainImpl.js"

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
