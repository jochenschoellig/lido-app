#!/bin/sh
# Builds the Mac app and installs it to /Applications/Lido.app, so it can be found via Spotlight.
# Usage: sh tools/install_mac_app.sh
set -e
cd "$(dirname "$0")/.."
xcodebuild -project Lido.xcodeproj -scheme Lido -destination "platform=macOS" -derivedDataPath build/DerivedData.noindex build | grep -E "error:|BUILD"
was_running=0
# The app was called Ospa until 2026-11-30; remove that copy once.
for name in Ospa Lido; do
    if pgrep -f "/Applications/$name.app/Contents/MacOS/$name" >/dev/null; then
        was_running=1
        osascript -e "quit app \"$name\""
        sleep 1
    fi
done
rm -rf /Applications/Ospa.app /Applications/Lido.app
ditto build/DerivedData.noindex/Build/Products/Debug/Lido.app /Applications/Lido.app
echo "Installed /Applications/Lido.app"
if [ "$was_running" = 1 ]; then open /Applications/Lido.app; fi
