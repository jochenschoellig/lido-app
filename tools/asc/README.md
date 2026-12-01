# App Store Connect API key

`tools/upload_release.sh` uploads with an App Store Connect API key when `~/.appstoreconnect/lido.env` exists,
so an expired Xcode account session does not stop a release. `swift tools/asc/builds.swift` shows the latest
builds with their processing state.

The key never goes into the repo. It lives in `~/.appstoreconnect/private_keys/AuthKey_<ID>.p8` (mode 600),
the key ID and issuer ID in `~/.appstoreconnect/lido.env`.

Set up once:
1. App Store Connect › Users and Access › Integrations › App Store Connect API › Team Keys
   (the Account Holder requests API access first). Create a key with the role **Admin**: xcodebuild signs with cloud-managed distribution certificates, which App Manager keys may not use ("Cloud signing permission error").
2. Download the `.p8` file (possible only once) and note the **Issuer ID** shown above the key list.
3. `sh tools/asc/install_key.sh ~/Downloads/AuthKey_<ID>.p8 <issuer ID>`

Revoke the key in App Store Connect if the Mac is lost or the file leaks.

Any other request: `swift tools/asc/api.swift GET|POST|PATCH|DELETE /v1/path [body.json]` prints the JSON answer
(for many calls, compile it once: copy it to `main.swift` and run `swiftc -O main.swift -o build/asc-api`).
