#!/bin/sh
# Raw App Store screenshots from the demo data: iPhone 6.9" and iPad 13", German and English.
# Usage: [KINDS="iphone ipad"] [LANGS="de en"] sh tools/app_store_screenshots.sh [output folder]
# (default build/appstore/raw)
# Debug-only launch arguments hide the demo footer and pick the light scene.
# Needs a Debug build for the simulator in build/DerivedData.noindex.
set -eu
cd "$(dirname "$0")/.."
OUT="${1:-build/appstore/raw}"
APP=build/DerivedData.noindex/Build/Products/Debug-iphonesimulator/Lido.app
BUNDLE=com.incentivests.lido

# name|launch arguments
SCENES='1-dashboard|-demoScenario summer
2-light|-demoScenario summer -openLight YES
3-temperature|-demoScenario summer -openTargetTemperature YES
4-cover|-demoScenario summer -openCover YES
5-filter|-demoScenario summer -openFilter YES
6-messages|-demoScenario messages
7-welcome|-controllerHost ""'
# For every scene: no "Demodaten" footer, light in the colour-changing scene.
COMMON="-hideFooter YES -demoLightScene 5"

udid() { xcrun simctl list devices available | grep -F "    $1 (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/'; }

mkdir -p "$OUT"
for entry in "iphone:iPhone 18 Pro Max" "ipad:iPad Pro 13-inch (M5)"; do
    kind=${entry%%:*}; name=${entry#*:}
    case " ${KINDS:-iphone ipad} " in *" $kind "*) ;; *) continue ;; esac
    id=$(udid "$name")
    xcrun simctl boot "$id" 2>/dev/null || true
    xcrun simctl bootstatus "$id" >/dev/null
    xcrun simctl status_bar "$id" override --time "9:41" --batteryState charged --batteryLevel 100 \
        --wifiBars 3 --cellularBars 4 --dataNetwork wifi 2>/dev/null || true
    xcrun simctl install "$id" "$APP"
    for lang in ${LANGS:-de en}; do
        echo "$SCENES" | while IFS='|' read -r scene args; do
            xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
            eval "xcrun simctl launch \"$id\" $BUNDLE -AppleLanguages \"($lang)\" -AppleLocale $([ $lang = de ] && echo de_DE || echo en_GB) $COMMON $args" >/dev/null
            sleep 8
            xcrun simctl io "$id" screenshot "$OUT/$kind-$lang-$scene.png" >/dev/null 2>&1
            echo "$OUT/$kind-$lang-$scene.png"
        done
    done
    xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
    xcrun simctl shutdown "$id"
done
