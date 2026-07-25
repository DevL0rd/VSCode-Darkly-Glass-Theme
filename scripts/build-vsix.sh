#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
OUTPUT="$ROOT_DIR/dist/darkly-glass-1.0.0.vsix"

if ! command -v npx >/dev/null; then
  echo "npx is required to build the VSIX." >&2
  exit 2
fi

mkdir -p "$ROOT_DIR/dist"
(
  cd "$ROOT_DIR/theme"
  npx --yes @vscode/vsce package --out "$OUTPUT"
)

echo "Built $OUTPUT"
