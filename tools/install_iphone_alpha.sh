#!/bin/sh
# Builds "Lido Alpha" (latest, not yet released changes; own bundle ID com.incentivests.lido.alpha, "ALPHA" in the icon)
# and installs it on a connected iPhone, next to the Lido from TestFlight.
# Usage: sh tools/install_iphone_alpha.sh [device UDID]   (default: the first paired, available physical iPhone)
set -e
cd "$(dirname "$0")/.."
udid="$1"
if [ -z "$udid" ]; then
    udid=$(xcrun devicectl list devices 2>/dev/null | awk '/available \(paired\)/ && /physical/ { for (i = 1; i <= NF; i++) if ($i == "(UDID)") { print $(i - 1); exit } }')
fi
[ -n "$udid" ] || { echo "No paired iPhone available. Unlock it and connect it (cable or same Wi-Fi)."; exit 1; }
# With an App Store Connect API key, signing does not depend on the Xcode account session (see tools/asc/README.md).
auth=""
if [ -f "$HOME/.appstoreconnect/lido.env" ]; then
    . "$HOME/.appstoreconnect/lido.env"
    auth="-authenticationKeyPath $HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8 -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID"
fi
log=build/alpha-iphone-build.log
mkdir -p build
if ! xcodebuild -project Lido.xcodeproj -scheme Lido -destination "id=$udid" -derivedDataPath build/Alpha.noindex \
    -allowProvisioningUpdates $auth \
    LIDO_BUNDLE_ID=com.incentivests.lido.alpha LIDO_DISPLAY_NAME="Lido Alpha" LIDO_APP_ICON=AppIconAlpha \
    build > "$log" 2>&1; then
    grep -E "error:" "$log" | head -20
    echo "Build failed, full log: $log"; exit 1
fi
app=build/Alpha.noindex/Build/Products/Debug-iphoneos/Lido.app
xcrun devicectl device install app --device "$udid" "$app" > build/alpha-iphone-install.log 2>&1 \
    || { tail -5 build/alpha-iphone-install.log; exit 1; }
echo "Installed Lido Alpha on $udid ($(plutil -extract CFBundleShortVersionString raw "$app/Info.plist"), commit $(plutil -extract LidoCommit raw "$app/Info.plist"))"
