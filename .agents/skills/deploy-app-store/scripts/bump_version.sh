#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../../.." && pwd)"
APP_PLIST="$REPO_ROOT/Murdles/Info.plist"
EXT_PLIST="$REPO_ROOT/Murdles StickerPackExtension/Info.plist"
PLIST_BUDDY="/usr/libexec/PlistBuddy"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--show | <short_version> [build_number]]

Examples:
  $(basename "$0") --show        Print and verify version/build across both targets
  $(basename "$0") 1.3           Set version to 1.3 (build 1, or increment if already 1.3)
  $(basename "$0") 1.3 2         Set version to 1.3 and build to 2
EOF
}

read_plist_key() {
  "$PLIST_BUDDY" -c "Print :$2" "$1"
}

write_plist_key() {
  "$PLIST_BUDDY" -c "Set :$2 $3" "$1"
}

show_and_verify() {
  local app_ver ext_ver app_build ext_build
  app_ver="$(read_plist_key "$APP_PLIST" CFBundleShortVersionString)"
  ext_ver="$(read_plist_key "$EXT_PLIST" CFBundleShortVersionString)"
  app_build="$(read_plist_key "$APP_PLIST" CFBundleVersion)"
  ext_build="$(read_plist_key "$EXT_PLIST" CFBundleVersion)"

  echo "Murdles/Info.plist:                    version=$app_ver build=$app_build"
  echo "Murdles StickerPackExtension/Info.plist: version=$ext_ver build=$ext_build"

  if [[ "$app_ver" != "$ext_ver" ]] || [[ "$app_build" != "$ext_build" ]]; then
    echo "Error: Version or build mismatch between app and extension targets." >&2
    return 1
  fi
}

if [[ $# -eq 0 ]] || [[ "${1:-}" == "--show" ]]; then
  show_and_verify
  exit 0
fi

if [[ "${1:-}" == "-h" ]] || [[ "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if [[ $# -gt 2 ]] || [[ "$1" == -* ]]; then
  usage >&2
  exit 1
fi

NEW_VER="$1"
NEW_BUILD="${2:-}"

CUR_VER="$(read_plist_key "$APP_PLIST" CFBundleShortVersionString)"
CUR_BUILD="$(read_plist_key "$APP_PLIST" CFBundleVersion)"

if [[ -z "$NEW_BUILD" ]]; then
  if [[ "$NEW_VER" == "$CUR_VER" ]]; then
    if [[ ! "$CUR_BUILD" =~ ^[0-9]+$ ]]; then
      echo "Error: Current CFBundleVersion '$CUR_BUILD' is not an integer; pass build_number explicitly." >&2
      exit 1
    fi
    NEW_BUILD=$((CUR_BUILD + 1))
  else
    NEW_BUILD="1"
  fi
fi

if [[ ! "$NEW_BUILD" =~ ^[0-9]+$ ]]; then
  echo "Error: build_number must be a positive integer (got '$NEW_BUILD')." >&2
  exit 1
fi

for plist in "$APP_PLIST" "$EXT_PLIST"; do
  write_plist_key "$plist" CFBundleShortVersionString "$NEW_VER"
  write_plist_key "$plist" CFBundleVersion "$NEW_BUILD"
done

show_and_verify
