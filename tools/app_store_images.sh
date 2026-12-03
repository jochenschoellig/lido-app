#!/bin/sh
# Renders the App Store images for all languages and devices from tools/appstore/text/<lang>.json and the raw
# screenshots (tools/app_store_screenshots.sh) into build/appstore/<device>-<lang>/.
# Usage: [LANGS="de en"] [DEVICES="iphone ipad mac"] sh tools/app_store_images.sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/appstore/spec
swiftc -O tools/app_store_art.swift -o build/app_store_art
for lang in ${LANGS:-$(ls tools/appstore/text | sed 's/\.json$//')}; do
    python3 -I tools/appstore/make_specs.py "$lang" build/appstore/spec
    for device in ${DEVICES:-iphone ipad mac}; do
        build/app_store_art "build/appstore/spec/$device-$lang.json" "build/appstore/$device-$lang" >/dev/null
    done
    echo "$lang"
done
