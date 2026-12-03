#!/bin/sh
# Raw App Store screenshots from the demo data: iPhone 6.9", iPad 13" and Mac, German and English.
# Usage: [KINDS="iphone ipad mac"] [LANGS="de en …"] sh tools/app_store_screenshots.sh [output folder]
# (default: all 26 app languages)
# (default build/appstore/raw)
# Debug-only launch arguments hide the demo footer and pick the light scene.
# Needs Debug builds for the simulator and the Mac in build/DerivedData.noindex. The Mac needs the screen recording
# permission for the terminal; the window opens at 1180 x 1020 pt, so the popovers fit inside.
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

ALL_LANGS="de en fr es ca it pt-PT nl sv da nb fi pl cs sk hu ro hr sl bg uk ru et lv lt el"
# Region for numbers and dates in the screenshots.
locale() {
    case $1 in
        de) echo de_DE ;; en) echo en_GB ;; pt-PT) echo pt_PT ;; nb) echo nb_NO ;; ca) echo ca_ES ;; sv) echo sv_SE ;;
        da) echo da_DK ;; cs) echo cs_CZ ;; uk) echo uk_UA ;; et) echo et_EE ;; sl) echo sl_SI ;; el) echo el_GR ;;
        *) echo "$1_$(echo "$1" | tr a-z A-Z)" ;;
    esac
}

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
    for lang in ${LANGS:-$ALL_LANGS}; do
        echo "$SCENES" | while IFS='|' read -r scene args; do
            xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
            eval "xcrun simctl launch \"$id\" $BUNDLE -AppleLanguages \"($lang)\" -AppleLocale $(locale $lang) $COMMON $args" >/dev/null
            sleep 8
            xcrun simctl io "$id" screenshot "$OUT/$kind-$lang-$scene.png" >/dev/null 2>&1
            echo "$OUT/$kind-$lang-$scene.png"
        done
    done
    xcrun simctl terminate "$id" "$BUNDLE" 2>/dev/null || true
    xcrun simctl shutdown "$id" 2>/dev/null || true
done

case " ${KINDS:-iphone ipad mac} " in *" mac "*) ;; *) exit 0 ;; esac
MAC_APP=build/DerivedData.noindex/Build/Products/Debug/Lido.app/Contents/MacOS/Lido
# Real windows are captured: keep the display awake, so the screen does not lock meanwhile.
caffeinate -d -i -w $$ &
HELPER=tools/appstore/mac_window.swift
for lang in ${LANGS:-$ALL_LANGS}; do
    echo "$SCENES" | grep -v welcome | while IFS='|' read -r scene args; do
        # The app activates itself (-activate, Debug only); that sometimes fails, so retry until the window is
        # active (colored traffic lights, tinted glass). -ApplePersistenceIgnoreState: after being killed, the app
        # would otherwise restore "no window".
        for attempt in 1 2 3 4 5; do
            eval "exec \"$MAC_APP\" -AppleLanguages \"($lang)\" -AppleLocale $(locale $lang) $COMMON $args \
                -activate YES -windowSize 1180x1020 -ApplePersistenceIgnoreState YES" >/dev/null 2>&1 &
            pid=$!
            sleep 10
            window=$(swift "$HELPER" id $pid)
            [ -n "$window" ] && screencapture -x -o -l "$window" "$OUT/mac-$lang-$scene.png" || true
            kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 1
            [ "$(swift "$HELPER" active "$OUT/mac-$lang-$scene.png" 2>/dev/null)" = active ] && break
        done
        echo "$OUT/mac-$lang-$scene.png"
    done
done
