// Uploads the App Store texts from tools/appstore/metadata/<lang>.json: the subtitle (and the support and privacy
// URLs) to the app information, description, keywords and promotional text to the iOS and macOS versions in
// preparation. Same languages and locales as tools/asc/upload_screenshots.swift; missing localizations are created.
// The English name "Lido – Pool Control" also goes to en-GB. Needs ~/.appstoreconnect/lido.env and the key.
// Usage: swift tools/asc/upload_metadata.swift [lang …]   (default: all)
import CryptoKit
import Foundation

let home = FileManager.default.homeDirectoryForCurrentUser.path
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }

let locales: [(lang: String, asc: [String])] = [
    ("de", ["de-DE"]), ("en", ["en-US", "en-GB"]), ("fr", ["fr-FR"]), ("es", ["es-ES"]), ("ca", ["ca"]),
    ("it", ["it"]), ("pt-PT", ["pt-PT"]), ("nl", ["nl-NL"]), ("sv", ["sv"]), ("da", ["da"]), ("nb", ["no"]),
    ("fi", ["fi"]), ("pl", ["pl"]), ("cs", ["cs"]), ("sk", ["sk"]), ("hu", ["hu"]), ("ro", ["ro"]), ("hr", ["hr"]),
    ("sl", ["sl-SI"]), ("uk", ["uk"]), ("ru", ["ru"]), ("el", ["el"]),
]
let bundleID = "com.incentivests.lido"
let website = "https://jochenschoellig.github.io/lido-app"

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

func localization(_ list: String, _ type: String, _ parent: (String, String), _ locale: String, _ extra: JSON) async -> String {
    if let found = items(await api("GET", "\(list)?limit=200")).first(where: { attribute($0, "locale") as? String == locale }) {
        return id(found)
    }
    var attributes = extra
    attributes["locale"] = locale
    return id(await api("POST", "/v1/\(type)", ["data": [
        "type": type, "attributes": attributes,
        "relationships": [parent.0: ["data": ["type": parent.0 + "s", "id": parent.1]]],
    ]])["data"] as! JSON)
}

let wanted = Set(CommandLine.arguments.dropFirst())
guard let app = items(await api("GET", "/v1/apps?filter[bundleId]=\(bundleID)")).first else { fail("App not found") }
guard let info = items(await api("GET", "/v1/apps/\(id(app))/appInfos")).first(where: {
    attribute($0, "state") as? String == "PREPARE_FOR_SUBMISSION" }) else { fail("No app information in preparation") }
let versions = items(await api("GET", "/v1/apps/\(id(app))/appStoreVersions?filter[appStoreState]=PREPARE_FOR_SUBMISSION")).map(id)

for (lang, ascLocales) in locales where wanted.isEmpty || wanted.contains(lang) {
    let file = "tools/appstore/metadata/\(lang).json"
    guard let data = FileManager.default.contents(atPath: file),
          let text = (try? JSONSerialization.jsonObject(with: data)) as? [String: String] else { fail("Cannot read \(file)") }
    let anchor = lang == "de" ? "#deutsch" : ""
    for locale in ascLocales {
        var infoAttributes: JSON = ["subtitle": text["subtitle"]!, "privacyPolicyUrl": "\(website)/privacy/\(anchor)"]
        if lang == "en" { infoAttributes["name"] = "Lido – Pool Control" }
        let infoLocalization = await localization("/v1/appInfos/\(id(info))/appInfoLocalizations", "appInfoLocalizations",
                                                  ("appInfo", id(info)), locale, ["name": "Lido – Pool Control"])
        await api("PATCH", "/v1/appInfoLocalizations/\(infoLocalization)", ["data": [
            "type": "appInfoLocalizations", "id": infoLocalization, "attributes": infoAttributes]])
        for version in versions {
            let versionLocalization = await localization("/v1/appStoreVersions/\(version)/appStoreVersionLocalizations",
                                                         "appStoreVersionLocalizations", ("appStoreVersion", version), locale, [:])
            await api("PATCH", "/v1/appStoreVersionLocalizations/\(versionLocalization)", ["data": [
                "type": "appStoreVersionLocalizations", "id": versionLocalization, "attributes": [
                    "description": text["description"]!, "keywords": text["keywords"]!,
                    "promotionalText": text["promotionalText"]!, "supportUrl": "\(website)/support/\(anchor)",
                ]]])
        }
        print("\(locale): done")
    }
}
