#!/bin/sh
# Builds the Mac app and installs it to /Applications/Ospa.app, so it can be found via Spotlight.
# Usage: sh tools/install_mac_app.sh
set -e
cd "$(dirname "$0")/.."
xcodebuild -project Ospa.xcodeproj -scheme Ospa -destination "platform=macOS" -derivedDataPath build/DerivedData.noindex build | grep -E "error:|BUILD"
was_running=0
if pgrep -f "Ospa.app/Contents/MacOS/Ospa" >/dev/null; then was_running=1; osascript -e 'quit app "Ospa"'; sleep 1; fi
rm -rf /Applications/Ospa.app
ditto build/DerivedData.noindex/Build/Products/Debug/Ospa.app /Applications/Ospa.app
echo "Installed /Applications/Ospa.app"
if [ "$was_running" = 1 ]; then open /Applications/Ospa.app; fi
