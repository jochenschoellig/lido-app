#!/bin/sh
# Archives Lido for iOS and macOS from the current commit and uploads both to App Store Connect (TestFlight).
# Run on a clean main after the release PR is merged. Signing is automatic (team VLE583E3EU, account in Xcode).
# Usage: sh tools/upload_release.sh
set -e
cd "$(dirname "$0")/.."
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
for platform in iOS macOS; do
    archive="build/release/Lido-$version-$platform.xcarchive"
    rm -rf "$archive" "build/release/export-$platform"
    run "archive-$platform" xcodebuild archive -project Lido.xcodeproj -scheme Lido -destination "generic/platform=$platform" \
        -archivePath "$archive" -allowProvisioningUpdates
    run "upload-$platform" xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist tools/ExportOptions.plist \
        -exportPath "build/release/export-$platform" -allowProvisioningUpdates
    echo "$platform: uploaded"
done
echo "Uploaded $version (build $(git rev-list --count HEAD), $(git rev-parse --short HEAD)). Next: tag v$version and create the GitHub release."
