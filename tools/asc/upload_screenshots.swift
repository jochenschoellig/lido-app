// Uploads the App Store images from build/appstore/<device>-<lang>/ to the App Store versions in preparation
// (iPhone 6.9" and iPad 13" to the iOS version, Mac to the macOS version). Creates missing version localizations,
// replaces the images already in a set and keeps the order 1–7. Needs ~/.appstoreconnect/lido.env and the key,
// like tools/asc/api.swift. Languages App Store Connect does not offer (Bulgarian, Estonian, Latvian, Lithuanian;
// user decision 2026-12-03) are skipped: those stores show the English page.
// Usage: swift tools/asc/upload_screenshots.swift [lang …]   (default: all)
import CryptoKit
import Foundation

let home = FileManager.default.homeDirectoryForCurrentUser.path
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }

/// Our image languages and the App Store Connect locales they go to.
let locales: [(lang: String, asc: [String])] = [
    ("de", ["de-DE"]), ("en", ["en-US", "en-GB"]), ("fr", ["fr-FR"]), ("es", ["es-ES"]), ("ca", ["ca"]),
    ("it", ["it"]), ("pt-PT", ["pt-PT"]), ("nl", ["nl-NL"]), ("sv", ["sv"]), ("da", ["da"]), ("nb", ["no"]),
    ("fi", ["fi"]), ("pl", ["pl"]), ("cs", ["cs"]), ("sk", ["sk"]), ("hu", ["hu"]), ("ro", ["ro"]), ("hr", ["hr"]),
    ("sl", ["sl-SI"]), ("uk", ["uk"]), ("ru", ["ru"]), ("el", ["el"]),
]
let devices: [(folder: String, platform: String, displayType: String)] = [
    ("iphone", "IOS", "APP_IPHONE_67"), ("ipad", "IOS", "APP_IPAD_PRO_3GEN_129"), ("mac", "MAC_OS", "APP_DESKTOP"),
]
let slides = ["1-hero", "2-light", "3-temperature", "4-cover", "5-messages", "6-filter", "7-local"]
let bundleID = "com.incentivests.lido"

// MARK: API

var env: [String: String] = [:]
guard let config = try? String(contentsOfFile: "\(home)/.appstoreconnect/lido.env", encoding: .utf8) else {
    fail("Missing ~/.appstoreconnect/lido.env")
}
for line in config.split(separator: "\n") where line.contains("=") && !line.hasPrefix("#") {
    let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces.union(["\""])) }
    env[parts[0]] = parts[1]
}
guard let keyID = env["ASC_KEY_ID"], let issuer = env["ASC_ISSUER_ID"],
      let pem = try? String(contentsOfFile: "\(home)/.appstoreconnect/private_keys/AuthKey_\(keyID).p8", encoding: .utf8),
      let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else { fail("Cannot read the API key") }

func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}
func token() -> String {
    let now = Int(Date().timeIntervalSince1970)
    let header = base64URL(try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"]))
    let claims = base64URL(try! JSONSerialization.data(withJSONObject: [
        "iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"]))
    let signature = try! key.signature(for: Data("\(header).\(claims)".utf8)).rawRepresentation
    return "\(header).\(claims).\(base64URL(signature))"
}

typealias JSON = [String: Any]

@discardableResult
func api(_ method: String, _ path: String, _ body: JSON? = nil) async -> JSON {
    var request = URLRequest(url: URL(string: path.hasPrefix("http") ? path : "https://api.appstoreconnect.apple.com\(path)")!)
    request.httpMethod = method
    request.setValue("Bearer \(token())", forHTTPHeaderField: "Authorization")
    if let body {
        request.httpBody = try! JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    for attempt in 1...3 {
        if let (data, response) = try? await URLSession.shared.data(for: request) {
            let status = (response as! HTTPURLResponse).statusCode
            if (200..<300).contains(status) {
                return data.isEmpty ? [:] : (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
            }
            if status < 500 || attempt == 3 {
                fail("\(method) \(path): HTTP \(status)\n\(String(decoding: data, as: UTF8.self))")
            }
        }
        try? await Task.sleep(for: .seconds(2 * attempt))
    }
    fail("\(method) \(path): no connection")
}

func items(_ json: JSON) -> [JSON] { json["data"] as? [JSON] ?? [] }
func id(_ item: JSON) -> String { item["id"] as! String }
func attribute(_ item: JSON, _ name: String) -> Any? { (item["attributes"] as? JSON)?[name] }

// MARK: Upload

func upload(_ file: String, to set: String) async -> String {
    let data = FileManager.default.contents(atPath: file)!
    let name = (file as NSString).lastPathComponent
    let reserved = await api("POST", "/v1/appScreenshots", ["data": [
        "type": "appScreenshots",
        "attributes": ["fileName": name, "fileSize": data.count],
        "relationships": ["appScreenshotSet": ["data": ["type": "appScreenshotSets", "id": set]]],
    ]])["data"] as! JSON
    for operation in attribute(reserved, "uploadOperations") as! [JSON] {
        var request = URLRequest(url: URL(string: operation["url"] as! String)!)
        request.httpMethod = operation["method"] as? String
        for header in operation["requestHeaders"] as? [JSON] ?? [] {
            request.setValue(header["value"] as? String, forHTTPHeaderField: header["name"] as! String)
        }
        let offset = operation["offset"] as! Int, length = operation["length"] as! Int
        guard let (_, response) = try? await URLSession.shared.upload(for: request, from: data.subdata(in: offset..<offset + length)),
              (200..<300).contains((response as! HTTPURLResponse).statusCode) else { fail("Upload of \(file) failed") }
    }
    let checksum = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    await api("PATCH", "/v1/appScreenshots/\(id(reserved))", ["data": [
        "type": "appScreenshots", "id": id(reserved),
        "attributes": ["uploaded": true, "sourceFileChecksum": checksum],
    ]])
    return id(reserved)
}

let wanted = Set(CommandLine.arguments.dropFirst())
guard let app = items(await api("GET", "/v1/apps?filter[bundleId]=\(bundleID)")).first else { fail("App not found") }
var versions: [String: String] = [:]
for version in items(await api("GET", "/v1/apps/\(id(app))/appStoreVersions?filter[appStoreState]=PREPARE_FOR_SUBMISSION")) {
    versions[attribute(version, "platform") as! String] = id(version)
}

for (lang, ascLocales) in locales where wanted.isEmpty || wanted.contains(lang) {
    for locale in ascLocales {
        for (platform, version) in versions.sorted(by: { $0.key < $1.key }) {
            let existing = items(await api("GET", "/v1/appStoreVersions/\(version)/appStoreVersionLocalizations?limit=200"))
            let localization: String
            if let found = existing.first(where: { attribute($0, "locale") as? String == locale }) {
                localization = id(found)
            } else {
                localization = id(await api("POST", "/v1/appStoreVersionLocalizations", ["data": [
                    "type": "appStoreVersionLocalizations",
                    "attributes": ["locale": locale],
                    "relationships": ["appStoreVersion": ["data": ["type": "appStoreVersions", "id": version]]],
                ]])["data"] as! JSON)
            }
            for device in devices where device.platform == platform {
                let sets = items(await api("GET", "/v1/appStoreVersionLocalizations/\(localization)/appScreenshotSets"))
                let set: String
                if let found = sets.first(where: { attribute($0, "screenshotDisplayType") as? String == device.displayType }) {
                    set = id(found)
                    for old in items(await api("GET", "/v1/appScreenshotSets/\(set)/appScreenshots")) {
                        await api("DELETE", "/v1/appScreenshots/\(id(old))")
                    }
                } else {
                    set = id(await api("POST", "/v1/appScreenshotSets", ["data": [
                        "type": "appScreenshotSets",
                        "attributes": ["screenshotDisplayType": device.displayType],
                        "relationships": ["appStoreVersionLocalization": [
                            "data": ["type": "appStoreVersionLocalizations", "id": localization]]],
                    ]])["data"] as! JSON)
                }
                var uploaded: [String] = []
                for slide in slides {
                    let file = "build/appstore/\(device.folder)-\(lang)/\(slide).png"
                    guard FileManager.default.fileExists(atPath: file) else { fail("Missing \(file)") }
                    uploaded.append(await upload(file, to: set))
                }
                await api("PATCH", "/v1/appScreenshotSets/\(set)/relationships/appScreenshots",
                          ["data": uploaded.map { ["type": "appScreenshots", "id": $0] }])
                print("\(locale) \(device.folder): \(uploaded.count) images")
            }
        }
    }
}
