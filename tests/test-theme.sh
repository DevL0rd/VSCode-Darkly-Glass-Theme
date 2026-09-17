#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
THEME="$ROOT_DIR/theme/themes/darkly-glass.json"

jq -e '
  .colors["editor.background"] == "#191919CC" and
  .colors["editorPane.background"] == "#00000000" and
  .colors["editorGroup.emptyBackground"] == "#00000000" and
  .colors["editorGroupHeader.tabsBackground"] == "#00000000" and
  .colors["editorGroupHeader.noTabsBackground"] == "#00000000" and
  .colors["titleBar.activeBackground"] == "#00000000" and
  .colors["titleBar.inactiveBackground"] == "#00000000" and
  .colors["activityBar.background"] == "#00000000" and
  .colors["sideBar.background"] == "#00000000" and
  .colors["sideBarSectionHeader.background"] == "#00000000" and
  .colors["panel.background"] == "#00000000" and
  .colors["panelSectionHeader.background"] == "#00000000" and
  .colors["statusBar.background"] == "#00000000" and
  .colors["statusBar.noFolderBackground"] == "#00000000" and
  .colors["minimap.background"] == "#00000000" and
  .colors["editorOverviewRuler.background"] == "#00000000" and
  .colors["input.background"] == "#00000040" and
  .colors["dropdown.background"] == "#00000040" and
  .colors["editorStickyScroll.background"] == "#00000060" and
  .colors["sideBarStickyScroll.background"] == "#00000060" and
  .colors["panelStickyScroll.background"] == "#00000060" and
  .colors["editor.lineHighlightBackground"] == "#00000024" and
  .colors["list.inactiveSelectionBackground"] == "#00000030" and
  .colors["agents.background"] == "#00000000" and
  .colors["agentsPanel.background"] == "#00000000"
' "$THEME" >/dev/null

opaque_backgrounds=$(jq -r '
  .colors
  | to_entries[]
  | select(.key | ascii_downcase | contains("background"))
  | select(.value | test("^#[0-9A-Fa-f]{6}(FF)?$"))
  | .key
' "$THEME")

allowed_opaque_backgrounds=$(printf '%s\n' \
  'activityBarBadge.background' \
  'activityErrorBadge.background' \
  'activityWarningBadge.background' \
  'agentsBadge.background' \
  'agentsUnreadBadge.background' \
  'button.background' \
  'button.hoverBackground' \
  'editorGutter.addedBackground' \
  'editorGutter.deletedBackground' \
  'editorGutter.modifiedBackground' \
  'editorIndentGuide.activeBackground' \
  'editorIndentGuide.activeBackground1' \
  'extensionButton.prominentBackground' \
  'extensionButton.prominentHoverBackground' \
  'menu.separatorBackground' \
  'progressBar.background' \
  'statusBarItem.prominentBackground' \
  'statusBarItem.prominentHoverBackground' \
  'statusBarItem.remoteBackground')

unexpected=$(comm -23 \
  <(printf '%s\n' "$opaque_backgrounds" | sort -u) \
  <(printf '%s\n' "$allowed_opaque_backgrounds" | sort -u))

if [[ -n $unexpected ]]; then
  printf 'Unexpected opaque theme backgrounds:\n%s\n' "$unexpected" >&2
  exit 1
fi

printf '%s\n' 'Theme transparency tests passed.'
