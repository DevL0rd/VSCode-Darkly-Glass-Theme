#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
MANAGER="$ROOT_DIR/lib/manage-settings.py"
TEST_DIR=$(mktemp -d)
trap 'rm -r -- "$TEST_DIR"' EXIT

settings="$TEST_DIR/settings.json"
state="$TEST_DIR/state.json"

printf '%s\n' '{' '  // keep this comment' '  "editor.fontSize": 14,' '  "workbench.colorTheme": "Old Theme",' '}' > "$settings"
cp "$settings" "$TEST_DIR/original.json"

python3 "$MANAGER" install --settings "$settings" --state "$state"
python3 - "$settings" <<'PY'
import json
import re
import sys
source = open(sys.argv[1], encoding="utf-8").read()
source = re.sub(r"//[^\n]*", "", source)
source = re.sub(r",(\s*[}\]])", r"\1", source)
data = json.loads(source)
assert data["workbench.colorTheme"] == "Darkly Glass"
assert data["window.controlsStyle"] == "custom"
assert "keep this comment" in open(sys.argv[1], encoding="utf-8").read()
PY

python3 "$MANAGER" uninstall --settings "$settings" --state "$state"
python3 - "$settings" <<'PY'
import json
import re
import sys
source = open(sys.argv[1], encoding="utf-8").read()
source = re.sub(r"//[^\n]*", "", source)
source = re.sub(r",(\s*[}\]])", r"\1", source)
data = json.loads(source)
assert data["workbench.colorTheme"] == "Old Theme"
assert "window.controlsStyle" not in data
assert "keep this comment" in open(sys.argv[1], encoding="utf-8").read()
PY

legacy_settings="$TEST_DIR/legacy-settings.json"
legacy_state="$TEST_DIR/legacy-state.json"
printf '%s\n' '{"workbench.colorTheme":"Darkly Glass","window.controlsStyle":"custom"}' > "$legacy_settings"
python3 "$MANAGER" install --settings "$legacy_settings" --state "$legacy_state" --adopt-legacy
python3 "$MANAGER" uninstall --settings "$legacy_settings" --state "$legacy_state"
python3 - "$legacy_settings" <<'PY'
import json
import sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
assert "workbench.colorTheme" not in data
assert "window.controlsStyle" not in data
PY

commented_tail="$TEST_DIR/commented-tail.json"
commented_state="$TEST_DIR/commented-tail-state.json"
printf '%s\n' '{' '  "editor.fontSize": 14 // trailing comment without comma' '}' > "$commented_tail"
python3 "$MANAGER" install --settings "$commented_tail" --state "$commented_state"
python3 - "$commented_tail" <<'PY'
import json
import re
import sys
source = open(sys.argv[1], encoding="utf-8").read()
source = re.sub(r"//[^\n]*", "", source)
source = re.sub(r",(\s*[}\]])", r"\1", source)
data = json.loads(source)
assert data["editor.fontSize"] == 14
assert data["workbench.colorTheme"] == "Darkly Glass"
assert data["window.controlsStyle"] == "custom"
PY

echo "Settings tests passed."
