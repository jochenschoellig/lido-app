// Lists the latest Lido builds in App Store Connect with their processing state, via the App Store Connect API.
// Needs ~/.appstoreconnect/lido.env (ASC_KEY_ID, ASC_ISSUER_ID) and ~/.appstoreconnect/private_keys/AuthKey_<ID>.p8.
// Usage: swift tools/asc/builds.swift [count]
import CryptoKit
import Foundation

let home = FileManager.default.homeDirectoryForCurrentUser.path
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }

var env: [String: String] = [:]
guard let config = try? String(contentsOfFile: "\(home)/.appstoreconnect/lido.env", encoding: .utf8) else {
    fail("Missing ~/.appstoreconnect/lido.env with ASC_KEY_ID and ASC_ISSUER_ID")
}
for line in config.split(separator: "\n") where line.contains("=") && !line.hasPrefix("#") {
    let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces.union(["\""])) }
    env[parts[0]] = parts[1]
}
guard let keyID = env["ASC_KEY_ID"], let issuer = env["ASC_ISSUER_ID"] else { fail("ASC_KEY_ID or ASC_ISSUER_ID missing") }
guard let pem = try? String(contentsOfFile: "\(home)/.appstoreconnect/private_keys/AuthKey_\(keyID).p8", encoding: .utf8),
      let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else { fail("Cannot read AuthKey_\(keyID).p8") }

func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}
let now = Int(Date().timeIntervalSince1970)
let header = base64URL(try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"]))
let claims = base64URL(try! JSONSerialization.data(withJSONObject: [
    "iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"]))
let signature = try! key.signature(for: Data("\(header).\(claims)".utf8)).rawRepresentation
let token = "\(header).\(claims).\(base64URL(signature))"

func get(_ path: String) async -> [String: Any] {
    var request = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com\(path)")!)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    guard let (data, response) = try? await URLSession.shared.data(for: request) else { fail("No connection to App Store Connect") }
    let status = (response as! HTTPURLResponse).statusCode
    if status != 200 { fail("App Store Connect answered \(status): \(String(decoding: data, as: UTF8.self))") }
    return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
}

let count = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "6"
let apps = await get("/v1/apps?filter[bundleId]=com.incentivests.lido")
guard let app = (apps["data"] as? [[String: Any]])?.first, let appID = app["id"] as? String else { fail("App not found") }
let builds = await get("/v1/builds?filter[app]=\(appID)&sort=-uploadedDate&limit=\(count)&include=preReleaseVersion")
let versions = Dictionary(uniqueKeysWithValues: ((builds["included"] as? [[String: Any]]) ?? []).map {
    ($0["id"] as! String, ($0["attributes"] as! [String: Any]))
})
for build in builds["data"] as? [[String: Any]] ?? [] {
    let a = build["attributes"] as! [String: Any]
    let rel = ((build["relationships"] as? [String: Any])?["preReleaseVersion"] as? [String: Any])?["data"] as? [String: Any]
    let v = rel.flatMap { versions[$0["id"] as! String] }
    let version = v?["version"] as? String ?? "?", platform = v?["platform"] as? String ?? "?"
    let uploaded = (a["uploadedDate"] as? String).flatMap { try? Date($0, strategy: .iso8601) }
        .map { $0.formatted(date: .numeric, time: .shortened) } ?? "?"
    print("\(version) (\(a["version"] ?? "?"))  \(platform.padding(toLength: 6, withPad: " ", startingAt: 0))  \(a["processingState"] ?? "?")  \(uploaded)")
}
