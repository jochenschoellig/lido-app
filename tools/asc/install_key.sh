#!/bin/sh
# Installs an App Store Connect API key for the upload script and tools/asc/builds.swift, outside the repo.
# Usage: sh tools/asc/install_key.sh <downloaded AuthKey_XXXX.p8> <issuer ID>
set -e
p8="$1"; issuer="$2"
[ -f "$p8" ] && [ -n "$issuer" ] || { echo "Usage: sh tools/asc/install_key.sh <AuthKey_XXXX.p8> <issuer ID>"; exit 1; }
id=$(basename "$p8" .p8 | sed 's/^AuthKey_//')
dir="$HOME/.appstoreconnect"
mkdir -p "$dir/private_keys" && chmod 700 "$dir" "$dir/private_keys"
mv "$p8" "$dir/private_keys/AuthKey_$id.p8" && chmod 600 "$dir/private_keys/AuthKey_$id.p8"
printf 'ASC_KEY_ID=%s\nASC_ISSUER_ID=%s\n' "$id" "$issuer" > "$dir/lido.env" && chmod 600 "$dir/lido.env"
echo "Installed key $id in $dir"
