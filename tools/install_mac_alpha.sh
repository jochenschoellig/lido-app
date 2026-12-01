#!/bin/sh
# Builds "Lido Alpha" (the Mac app with the latest, not yet released changes) and installs it to
# /Applications/Lido Alpha.app, next to the Lido from TestFlight. Own bundle ID (com.incentivests.lido.alpha), so it has
# its own settings and never replaces the TestFlight version; "ALPHA" in the icon. Restarts it if it was running.
# Usage: sh tools/install_mac_alpha.sh
set -e
cd "$(dirname "$0")/.."
app="/Applications/Lido Alpha.app"
log=build/alpha-build.log
mkdir -p build
if ! xcodebuild -project Lido.xcodeproj -scheme Lido -destination "platform=macOS" -derivedDataPath build/Alpha.noindex \
    -allowProvisioningUpdates \
    LIDO_BUNDLE_ID=com.incentivests.lido.alpha LIDO_DISPLAY_NAME="Lido Alpha" LIDO_APP_ICON=AppIconAlpha \
    build > "$log" 2>&1; then
    grep -E "error:" "$log" | head -20
    echo "Build failed, full log: $log"; exit 1
fi
was_running=0
if pgrep -f "$app/Contents/MacOS/Lido" >/dev/null; then
    was_running=1
    osascript -e 'quit app id "com.incentivests.lido.alpha"'
    # Wait until it has really exited, otherwise starting the new copy can fail ("Launch failed").
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "$app/Contents/MacOS/Lido" >/dev/null || break; sleep 0.5; done
fi
rm -rf "$app"
ditto build/Alpha.noindex/Build/Products/Debug/Lido.app "$app"
# Finder and Dock cache app icons; touching and re-registering the bundle makes them show a changed icon.
touch "$app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"
echo "Installed $app ($(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"), commit $(plutil -extract LidoCommit raw "$app/Contents/Info.plist"))"
if [ "$was_running" = 1 ]; then open "$app" 2>/dev/null || { sleep 2; open "$app"; }; fi
