#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
MANAGER="$ROOT_DIR/lib/manage-kwin.sh"
TEST_DIR=$(mktemp -d)
trap 'rm -r -- "$TEST_DIR"' EXIT

mkdir -p "$TEST_DIR/bin" "$TEST_DIR/config" "$TEST_DIR/state"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$TEST_DIR/bin/qdbus6"
chmod +x "$TEST_DIR/bin/qdbus6"

export XDG_CONFIG_HOME="$TEST_DIR/config"
export PATH="$TEST_DIR/bin:$PATH"

kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses discord
kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurMatching --type bool false

"$MANAGER" install "$TEST_DIR/state" >/dev/null
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses) == $'discord\ncode' ]]
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurMatching) == true ]]

"$MANAGER" install "$TEST_DIR/state" >/dev/null
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses) == $'discord\ncode' ]]

kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses $'discord\ncode\nempryo-desktop'
"$MANAGER" uninstall "$TEST_DIR/state" >/dev/null
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses) == $'discord\nempryo-desktop' ]]
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurMatching) == false ]]

mkdir -p "$TEST_DIR/empty-config" "$TEST_DIR/empty-state"
export XDG_CONFIG_HOME="$TEST_DIR/empty-config"
"$MANAGER" install "$TEST_DIR/empty-state" >/dev/null
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses) == code ]]
"$MANAGER" uninstall "$TEST_DIR/empty-state" >/dev/null
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses --default missing) == missing ]]
[[ $(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurMatching --default missing) == missing ]]

echo "KWin settings tests passed."
