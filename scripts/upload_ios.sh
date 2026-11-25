#!/usr/bin/env bash
#
# scripts/upload_ios.sh
#
# Uploads an existing Xcode archive to App Store Connect. It never builds
# and never touches pubspec.yaml or Xcode version settings.
#
# Usage (from any folder inside a Flutter project):
#   ./scripts/upload_ios.sh                     Newest archive for this project
#   ./scripts/upload_ios.sh path/to/X.xcarchive A specific archive
#
# Optional overrides:
#   TEAM_ID=XXXXXXXXXX   Use a different Apple Developer team.
#   ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID
#                        App Store Connect API key, used instead of the Xcode Apple ID.

set -euo pipefail

readonly TEAM_ID="${TEAM_ID:-AS3XS3J9LP}"
readonly ARCHIVES_DIR="${HOME}/Library/Developer/Xcode/Archives"
readonly PBXPROJ="ios/Runner.xcodeproj/project.pbxproj"

fail() {
  echo "Error: $*" >&2
  exit 1
}

# Read a key from an archive's ApplicationProperties (bundle id, version, build).
archive_value() {
  /usr/libexec/PlistBuddy -c "Print :ApplicationProperties:$2" "$1/Info.plist" 2>/dev/null || true
}

cd "$(dirname "$0")/.."
[[ -f "${PBXPROJ}" ]] || fail "${PBXPROJ} not found. Run this from a Flutter project with an iOS target."
command -v xcodebuild >/dev/null || fail "xcodebuild not found. Install Xcode command line tools."

# The main app has the shortest bundle id; tests and extensions
# (RunnerTests, notification extensions) append suffixes to it.
bundle_id="$(grep -E 'PRODUCT_BUNDLE_IDENTIFIER = ' "${PBXPROJ}" \
  | sed -E 's/.*= "?([^";]+)"?;.*/\1/' \
  | sort -u \
  | awk '{ print length, $0 }' | sort -n | head -n 1 | cut -d' ' -f2-)"
[[ -n "${bundle_id}" ]] || fail "Could not read the bundle identifier from ${PBXPROJ}."

if [[ $# -ge 1 ]]; then
  archive="$1"
else
  # Pick the most recent Xcode archive whose bundle id matches this project.
  archive=""
  newest=0
  while IFS= read -r -d '' candidate; do
    [[ "$(archive_value "${candidate}" CFBundleIdentifier)" == "${bundle_id}" ]] || continue
    modified="$(stat -f %m "${candidate}")"
    if (( modified > newest )); then
      newest="${modified}"
      archive="${candidate}"
    fi
  done < <(find "${ARCHIVES_DIR}" -maxdepth 2 -type d -name '*.xcarchive' -print0 2>/dev/null)
fi

[[ -n "${archive}" && -d "${archive}" ]] \
  || fail "No archive found for ${bundle_id}. Create one in Xcode with Product > Archive."

version="$(archive_value "${archive}" CFBundleShortVersionString)"
build="$(archive_value "${archive}" CFBundleVersion)"

echo "Archive:   ${archive}"
echo "Bundle ID: ${bundle_id}"
echo "Version:   ${version} (${build})"
read -r -p "Upload this build to App Store Connect? [y/N] " answer
[[ "${answer}" =~ ^[Yy]$ ]] || { echo "Cancelled."; exit 0; }

# Temporary folder for export settings; removed automatically on exit.
work_dir="$(mktemp -d)"
trap 'rm -rf "${work_dir}"' EXIT

# destination=upload sends the archive straight to App Store Connect.
cat > "${work_dir}/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${TEAM_ID}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

# Use API key auth when all three values are set; otherwise use the Apple ID in Xcode.
auth_args=()
if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
  auth_args=(
    -authenticationKeyPath "${ASC_KEY_PATH}"
    -authenticationKeyID "${ASC_KEY_ID}"
    -authenticationKeyIssuerID "${ASC_ISSUER_ID}"
  )
fi

echo "Uploading ${version} (${build})..."
# The "+" expansion keeps an empty auth_args safe under set -u on macOS bash 3.2.
xcodebuild -exportArchive \
  -archivePath "${archive}" \
  -exportOptionsPlist "${work_dir}/ExportOptions.plist" \
  -exportPath "${work_dir}/export" \
  -allowProvisioningUpdates \
  ${auth_args[@]+"${auth_args[@]}"}

echo "Done. ${version} (${build}) will appear in App Store Connect after processing (about 5 to 30 minutes)."
