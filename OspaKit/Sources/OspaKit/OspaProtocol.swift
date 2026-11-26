import CryptoKit
import Foundation

/// Protocol logic of the controller WebSocket, independent of the transport.
///
/// It turns incoming frames into state updates and outgoing frames, so it can be tested
/// without a network connection. It never answers with `m_` commands on its own: writes only happen
/// when the app explicitly sends an `OspaCommand` through `OspaClient.send(_:)`.
public struct OspaProtocol: Sendable {
    public static let defaultPort = 56525
    public static let path = "/user"
    public static let heartbeatInterval: Duration = .seconds(10)
    public static let heartbeat = #"{"code":200,"msg":"heartbeat"}"#

    public enum Event: Sendable, Equatable {
        /// Login succeeded (`accessAllowed: true`).
        case loggedIn
        /// The controller rejected the password (`accessAllowed: false`).
        case accessDenied
        /// The state changed after merging a message.
        case state(PoolState)
    }

    public private(set) var state = PoolState()
    private let password: String

    public init(password: String = "") {
        self.password = password
    }

    public static func url(host: String, port: Int = defaultPort) -> URL? {
        URL(string: "ws://\(host):\(port)\(path)")
    }

    /// Answer to the login challenge: lowercase hex SHA-1 of `accessKey + password`.
    public static func accessKeyBack(accessKey: String, password: String) -> String {
        Insecure.SHA1.hash(data: Data((accessKey + password).utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// Handles one text frame. Returns the frames to send back and the resulting events.
    public mutating func handle(text: String) -> (replies: [String], events: [Event]) {
        guard let message = try? JSONDecoder().decode([String: DatapointValue].self, from: Data(text.utf8)) else {
            return ([], [])
        }
        if case .string(let accessKey)? = message["accessKey"] {
            let reply = #"{"accessKeyBack":""# + Self.accessKeyBack(accessKey: accessKey, password: password) + #""}"#
            return ([reply], [])
        }
        if let allowed = message["accessAllowed"]?.boolValue {
            return ([], [allowed ? .loggedIn : .accessDenied])
        }
        let before = state
        state.apply(message)
        return ([], state == before ? [] : [.state(state)])
    }
}
