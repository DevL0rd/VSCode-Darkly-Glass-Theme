#!/usr/bin/env bash

set -euo pipefail

APP_ROOT=${1:-/usr/share/code/resources/app}
PRODUCT_JSON="$APP_ROOT/product.json"

if [[ ! -f "$PRODUCT_JSON" ]]; then
  echo "VS Code product.json was not found at $PRODUCT_JSON" >&2
  exit 2
fi

failures=0
while IFS= read -r relative_path; do
  file_path="$APP_ROOT/out/$relative_path"
  expected=$(jq -r --arg key "$relative_path" '.checksums[$key]' "$PRODUCT_JSON")
  if [[ ! -f "$file_path" ]]; then
    echo "MISSING  $relative_path"
    failures=$((failures + 1))
    continue
  fi
  actual=$(openssl dgst -sha256 -binary "$file_path" | base64 -w0 | tr -d '=')
  if [[ "$actual" != "$expected" ]]; then
    echo "MISMATCH $relative_path"
    failures=$((failures + 1))
  fi
done < <(jq -r '.checksums | keys[]' "$PRODUCT_JSON")

if (( failures > 0 )); then
  echo "$failures checksum-protected VS Code file(s) differ from product.json." >&2
  exit 1
fi

echo "All checksum-protected VS Code files match product.json."
