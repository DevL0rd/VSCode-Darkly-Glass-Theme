#!/usr/bin/env bash

set -euo pipefail

MODE=${1:-}
STATE_DIR=${2:-}
GROUP=Effect-better-blur-dx
SENTINEL=__DARKLY_GLASS_MISSING__

if [[ "$MODE" != install && "$MODE" != uninstall ]]; then
  echo "Usage: manage-kwin.sh <install|uninstall> <state-directory>" >&2
  exit 2
fi

if [[ -z "$STATE_DIR" ]]; then
  echo "A state directory is required." >&2
  exit 2
fi

if ! command -v kreadconfig6 >/dev/null || ! command -v kwriteconfig6 >/dev/null; then
  echo "KDE configuration tools are unavailable; skipping Better Blur DX configuration."
  exit 0
fi

mkdir -p "$STATE_DIR"

read_key() {
  kreadconfig6 --file kwinrc --group "$GROUP" --key "$1" --default "$SENTINEL"
}

write_key() {
  kwriteconfig6 --file kwinrc --group "$GROUP" --key "$1" "$2"
}

delete_key() {
  kwriteconfig6 --file kwinrc --group "$GROUP" --key "$1" --delete
}

has_class() {
  local classes=$1
  local wanted=$2
  local line
  while IFS= read -r line; do
    [[ "$line" == "$wanted" ]] && return 0
  done <<< "$classes"
  return 1
}

without_class() {
  local classes=$1
  local unwanted=$2
  local line
  local kept=()
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != "$unwanted" ]] && kept+=("$line")
  done <<< "$classes"
  local IFS=$'\n'
  printf '%s' "${kept[*]}"
}

reload_kwin() {
  if command -v qdbus6 >/dev/null; then
    qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
    qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect better_blur_dx >/dev/null 2>&1 || true
  fi
}

if [[ "$MODE" == install ]]; then
  previous_classes=$(read_key WindowClasses)
  previous_matching=$(read_key BlurMatching)

  if [[ ! -f "$STATE_DIR/kwin-initialized" ]]; then
    printf '%s' "$previous_classes" > "$STATE_DIR/kwin-window-classes.before"
    printf '%s' "$previous_matching" > "$STATE_DIR/kwin-blur-matching.before"
    : > "$STATE_DIR/kwin-initialized"
  fi

  current_classes=$previous_classes
  [[ "$current_classes" == "$SENTINEL" ]] && current_classes=
  if ! has_class "$current_classes" code; then
    if [[ -n "$current_classes" ]]; then
      current_classes="$current_classes"$'\n'code
    else
      current_classes=code
    fi
  fi

  write_key WindowClasses "$current_classes"
  kwriteconfig6 --file kwinrc --group "$GROUP" --key BlurMatching --type bool true
  printf '%s' "$current_classes" > "$STATE_DIR/kwin-window-classes.installed"
  printf '%s' true > "$STATE_DIR/kwin-blur-matching.installed"
  reload_kwin
  echo "Configured Better Blur DX matching for the code window class."
  exit 0
fi

if [[ ! -f "$STATE_DIR/kwin-initialized" ]]; then
  echo "No saved KWin state was found; leaving KWin unchanged."
  exit 0
fi

current_classes=$(read_key WindowClasses)
current_matching=$(read_key BlurMatching)
installed_classes=$(<"$STATE_DIR/kwin-window-classes.installed")
installed_matching=$(<"$STATE_DIR/kwin-blur-matching.installed")
previous_classes=$(<"$STATE_DIR/kwin-window-classes.before")
previous_matching=$(<"$STATE_DIR/kwin-blur-matching.before")

if [[ "$previous_classes" != "$SENTINEL" ]] && has_class "$previous_classes" code; then
  echo "Keeping the code window class, which was configured before installation."
else
  remaining_classes=$(without_class "$current_classes" code)
  if [[ -z "$remaining_classes" && "$previous_classes" == "$SENTINEL" ]]; then
    delete_key WindowClasses
  else
    write_key WindowClasses "$remaining_classes"
  fi
fi

if [[ "$current_matching" == "$installed_matching" ]]; then
  if [[ "$previous_matching" == "$SENTINEL" ]]; then
    delete_key BlurMatching
  else
    write_key BlurMatching "$previous_matching"
  fi
else
  echo "Preserving user-modified Better Blur DX BlurMatching."
fi

reload_kwin
echo "Restored saved Better Blur DX configuration."
