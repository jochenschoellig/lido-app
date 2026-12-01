// Sends one request to the App Store Connect API and prints the JSON answer.
// Needs ~/.appstoreconnect/lido.env and the key, like tools/asc/builds.swift (see tools/asc/README.md).
// Usage: swift tools/asc/api.swift GET|POST|PATCH|DELETE /v1/path [body.json]
import CryptoKit
import Foundation

let home = FileManager.default.homeDirectoryForCurrentUser.path
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }
let args = CommandLine.arguments
guard args.count >= 3 else { fail("Usage: swift tools/asc/api.swift METHOD /v1/path [body.json]") }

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
let now = Int(Date().timeIntervalSince1970)
let header = base64URL(try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"]))
let claims = base64URL(try! JSONSerialization.data(withJSONObject: [
    "iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"]))
let signature = try! key.signature(for: Data("\(header).\(claims)".utf8)).rawRepresentation
let token = "\(header).\(claims).\(base64URL(signature))"

var request = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com\(args[2])")!)
request.httpMethod = args[1]
request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
if args.count > 3 {
    request.httpBody = FileManager.default.contents(atPath: args[3])
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
}
guard let (data, response) = try? await URLSession.shared.data(for: request) else { fail("No connection") }
let status = (response as! HTTPURLResponse).statusCode
if let object = try? JSONSerialization.jsonObject(with: data),
   let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) {
    print(String(decoding: pretty, as: UTF8.self))
} else if !data.isEmpty {
    print(String(decoding: data, as: UTF8.self))
}
if !(200..<300).contains(status) { fail("HTTP \(status)") }
