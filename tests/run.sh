#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

"$ROOT_DIR/tests/test-patcher.sh"
"$ROOT_DIR/tests/test-theme.sh"
"$ROOT_DIR/tests/test-settings.sh"
"$ROOT_DIR/tests/test-kwin.sh"
"$ROOT_DIR/tests/test-update-notification.sh"
"$ROOT_DIR/tests/test-install-cycle.sh"

echo "All tests passed."
