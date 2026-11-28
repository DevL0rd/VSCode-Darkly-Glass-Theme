#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TEST_DIR=$(mktemp -d "${TMPDIR:-/var/tmp}/darkly-glass-update-notification.XXXXXX")
trap 'rm -r -- "$TEST_DIR"' EXIT
SYSTEM="$TEST_DIR/system"
LOG="$SYSTEM/update.log"
export CALLS="$TEST_DIR/notifications.log"

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  echo "run this as a regular user" >&2
  exit 2
fi

mkdir -p "$TEST_DIR/bin" "$SYSTEM"
cp "$ROOT_DIR/packaging/reapply-after-update" "$SYSTEM/reapply-after-update"
printf '%s\n%s\n' "$(id -un)" "/home/example/checkout" > "$SYSTEM/owner"
printf '%s\n' '#!/usr/bin/env bash' 'if [[ -n ${PATCH_FAILS:-} ]]; then echo "$PATCH_FAILS" >&2; exit 1; fi' 'exit 0' > "$SYSTEM/patch-vscode"
printf '%s\n' '#!/usr/bin/env bash' 'shift 3' 'shift 2' 'while [[ $1 == *=* ]]; do shift; done' 'exec "$@"' > "$TEST_DIR/bin/runuser"
printf '%s\n' '#!/usr/bin/env bash' \
  'if [[ -n ${GDBUS_FAILS:-} ]]; then echo "$GDBUS_FAILS" >&2; exit 1; fi' \
  'printf "%s\n" "$*" >> "$CALLS"' > "$TEST_DIR/bin/gdbus"
chmod +x "$SYSTEM/reapply-after-update" "$SYSTEM/patch-vscode" "$TEST_DIR/bin/runuser" "$TEST_DIR/bin/gdbus"
export PATH="$TEST_DIR/bin:$PATH"

run_hook() {
  "$SYSTEM/reapply-after-update" 2>&1 | cat > "$TEST_DIR/hook.out"
}

run_hook
[[ ! -e $CALLS ]]
[[ ! -s $LOG ]]

PATCH_FAILS="/usr/share/code/resources/app/out/main.js: Unsupported or partially patched source layout" run_hook
[[ $(wc -l < "$CALLS") == 1 ]]
rg -qF -- 'Darkly Glass patch failed' "$CALLS"
rg -qF -- "{'urgency': <byte 2>} 0" "$CALLS"
rg -qF -- "$LOG" "$CALLS"
rg -qF -- 'run ./install.sh in /home/example/checkout' "$CALLS"
rg -qF -- 'Unsupported or partially patched source layout' "$LOG"

: > "$CALLS"
PATCH_FAILS="broken" GDBUS_FAILS="no notification service on the bus" run_hook
rg -qF -- 'could not send the "Darkly Glass patch failed" desktop notification: no notification service on the bus' "$TEST_DIR/hook.out"

rm "$SYSTEM/owner"
if "$SYSTEM/reapply-after-update" >/dev/null 2>&1; then
  echo "a missing owner file must fail the hook" >&2
  exit 1
fi

echo "Update notification test passed."
