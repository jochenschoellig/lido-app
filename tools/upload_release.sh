#!/bin/sh
# Archives Lido for iOS and macOS from the current commit and uploads both to App Store Connect.
# Run on a clean main after the release PR is merged. Signing is automatic with the team from Config/Local.xcconfig.
# Usage: sh tools/upload_release.sh               TestFlight build with the BETA icon (AppIconBeta), build = commit count
#        sh tools/upload_release.sh --app-store   App Store build with the plain icon, build = commit count + ".1"
# A TestFlight build is never released in the App Store: it carries the BETA badge. For the App Store, upload the
# same commit again with --app-store; the suffix keeps the build number unique and higher than the beta's.
set -e
cd "$(dirname "$0")/.."
case "${1:-}" in
    "") variant="LIDO_APP_ICON=AppIconBeta"; suffix=""; label="TestFlight (BETA icon)" ;;
    --app-store) variant="LIDO_APP_ICON=AppIcon"; suffix=".1"; label="App Store (plain icon)" ;;
    *) echo "Unknown option $1"; exit 1 ;;
esac
if [ -n "$(git status --porcelain)" ]; then echo "Uncommitted changes: commit first, the build would be marked dirty."; exit 1; fi
version=$(xcodebuild -project Lido.xcodeproj -scheme Lido -showBuildSettings 2>/dev/null | awk '/ MARKETING_VERSION =/ {print $3; exit}')
# Runs a step with its output in a log file and stops the script if it fails. The log stays in build/release.
run() {
    log="build/release/$1.log"; shift
    if ! "$@" > "$log" 2>&1; then
        grep -E "error:|^  " "$log" | head -20
        echo "Failed, full log: $log"; exit 1
    fi
}
mkdir -p build/release
# With an App Store Connect API key the upload does not depend on the Xcode account session (see tools/asc/README.md).
auth=""
if [ -f "$HOME/.appstoreconnect/lido.env" ]; then
    . "$HOME/.appstoreconnect/lido.env"
    auth="-authenticationKeyPath $HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8 -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID"
    echo "Using App Store Connect API key $ASC_KEY_ID"
fi
echo "Variant: $label"
for platform in iOS macOS; do
    archive="build/release/Lido-$version-$platform.xcarchive"
    rm -rf "$archive" "build/release/export-$platform"
    run "archive-$platform" xcodebuild archive -project Lido.xcodeproj -scheme Lido -destination "generic/platform=$platform" \
        -archivePath "$archive" -allowProvisioningUpdates $auth $variant LIDO_BUILD_SUFFIX="$suffix"
    run "upload-$platform" xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist tools/ExportOptions.plist \
        -exportPath "build/release/export-$platform" -allowProvisioningUpdates $auth
    echo "$platform: uploaded"
done
echo "Uploaded $version (build $(git rev-list --count HEAD)$suffix, $(git rev-parse --short HEAD)), $label. Next: tag v$version and create the GitHub release. Processing state: swift tools/asc/builds.swift"
