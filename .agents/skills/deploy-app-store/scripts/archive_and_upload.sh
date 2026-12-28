#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$SKILL_DIR/../../.." && pwd)"

PROJECT="$REPO_ROOT/Murdles.xcodeproj"
SCHEME="Murdles StickerPackExtension"
EXPORT_OPTIONS="$SKILL_DIR/resources/ExportOptions.plist"
PLIST_BUDDY="/usr/libexec/PlistBuddy"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--dry-run | --archive-only | --upload]

Modes:
  --dry-run       Build Release unsigned into /tmp/murdles-deploy-dryrun and verify built Info.plists
  --archive-only  Create signed .xcarchive at /tmp/murdles-release/Murdles.xcarchive
  --upload        Archive and upload to App Store Connect (default)

Optional App Store Connect API key environment variables (for --archive-only / --upload):
  ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID
EOF
}

MODE="upload"
if [[ $# -gt 1 ]]; then
  usage >&2
  exit 1
elif [[ $# -eq 1 ]]; then
  case "$1" in
    --dry-run) MODE="dry-run" ;;
    --archive-only) MODE="archive-only" ;;
    --upload) MODE="upload" ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: Unknown option '$1'." >&2
      usage >&2
      exit 1
      ;;
  esac
fi

verify_built_plists() {
  local products_dir="$1"
  local app_plist="$products_dir/Murdles.app/Info.plist"
  local ext_plist="$products_dir/Murdles.app/PlugIns/Murdles StickerPackExtension.appex/Info.plist"

  for plist in "$app_plist" "$ext_plist"; do
    if [[ ! -f "$plist" ]]; then
      echo "Error: Expected built Info.plist not found at '$plist'." >&2
      return 1
    fi
  done

  local app_ver app_build app_min ext_ver ext_build ext_min
  app_ver="$("$PLIST_BUDDY" -c "Print :CFBundleShortVersionString" "$app_plist")"
  app_build="$("$PLIST_BUDDY" -c "Print :CFBundleVersion" "$app_plist")"
  app_min="$("$PLIST_BUDDY" -c "Print :MinimumOSVersion" "$app_plist")"

  ext_ver="$("$PLIST_BUDDY" -c "Print :CFBundleShortVersionString" "$ext_plist")"
  ext_build="$("$PLIST_BUDDY" -c "Print :CFBundleVersion" "$ext_plist")"
  ext_min="$("$PLIST_BUDDY" -c "Print :MinimumOSVersion" "$ext_plist")"

  echo "Built Murdles.app:                    version=$app_ver build=$app_build MinimumOSVersion=$app_min"
  echo "Built Murdles StickerPackExtension:   version=$ext_ver build=$ext_build MinimumOSVersion=$ext_min"

  if [[ "$app_ver" != "$ext_ver" ]] || [[ "$app_build" != "$ext_build" ]] || [[ "$app_min" != "$ext_min" ]]; then
    echo "Error: Built metadata mismatch between Murdles.app and Murdles StickerPackExtension.appex." >&2
    return 1
  fi
}

if [[ "$MODE" == "dry-run" ]]; then
  DERIVED_DATA="/tmp/murdles-deploy-dryrun"
  rm -rf "$DERIVED_DATA"
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGNING_ALLOWED=NO \
    clean build
  verify_built_plists "$DERIVED_DATA/Build/Products/Release-iphoneos"
  exit 0
fi

RELEASE_DIR="/tmp/murdles-release"
ARCHIVE_PATH="$RELEASE_DIR/Murdles.xcarchive"
EXPORT_PATH="$RELEASE_DIR/export"
rm -rf "$ARCHIVE_PATH" "$EXPORT_PATH"
mkdir -p "$RELEASE_DIR"

AUTH_ARGS=()
if [[ -n "${ASC_KEY_PATH:-}" ]] || [[ -n "${ASC_KEY_ID:-}" ]] || [[ -n "${ASC_ISSUER_ID:-}" ]]; then
  if [[ -z "${ASC_KEY_PATH:-}" ]] || [[ -z "${ASC_KEY_ID:-}" ]] || [[ -z "${ASC_ISSUER_ID:-}" ]]; then
    echo "Error: Set all three of ASC_KEY_PATH, ASC_KEY_ID, and ASC_ISSUER_ID when using API key authentication." >&2
    exit 1
  fi
  AUTH_ARGS=(
    -authenticationKeyPath "$ASC_KEY_PATH"
    -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  )
fi

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
  archive

if [[ "$MODE" == "upload" ]]; then
  xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -exportPath "$EXPORT_PATH" \
    -allowProvisioningUpdates \
    ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"}
fi
