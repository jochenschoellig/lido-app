import Foundation
import Testing
@testable import OspaKit

@Suite struct OspaProtocolTests {
    @Test func accessKeyBackIsSHA1OfKeyAndPassword() {
        // Reference values computed with Python's hashlib.
        #expect(OspaProtocol.accessKeyBack(accessKey: "848873933", password: "") == "c4b96d3875475a4d957d1e25e5fb870ed3f6d739")
        #expect(OspaProtocol.accessKeyBack(accessKey: "848873933", password: "secret") == "de59e196f6c9511eeaa186aede1b0108688d5bcd")
    }

    @Test func answersChallengeAndReportsLogin() {
        var proto = OspaProtocol()
        let challenge = proto.handle(text: #"{"accessKey":"848873933"}"#)
        #expect(challenge.replies == [#"{"accessKeyBack":"c4b96d3875475a4d957d1e25e5fb870ed3f6d739"}"#])
        #expect(challenge.events.isEmpty)

        #expect(proto.handle(text: #"{"accessAllowed":true}"#).events == [.loggedIn])
        #expect(proto.handle(text: #"{"accessAllowed":false}"#).events == [.accessDenied])
    }

    @Test func mergesStateAndSkipsUnchangedMessages() {
        var proto = OspaProtocol()
        let first = proto.handle(text: #"{"m_TempIst_1_2":20.2,"m_FilteranlageBetrieb":false}"#)
        #expect(first.events.count == 1)
        #expect(proto.state.waterTemperature == 20.2)

        #expect(proto.handle(text: #"{"m_TempIst_1_2":20.2}"#).events.isEmpty)
        #expect(proto.handle(text: "not json").events.isEmpty)
    }

    @Test func neverRepliesWithControlCommands() {
        var proto = OspaProtocol()
        for text in [#"{"accessKey":"1"}"#, #"{"accessAllowed":true}"#, #"{"m_Uws1SchwimmbeckenEin":true}"#] {
            for reply in proto.handle(text: text).replies {
                #expect(!reply.contains("\"m_"))
            }
        }
    }

    @Test func url() {
        #expect(OspaProtocol.url(host: "192.0.2.10")?.absoluteString == "ws://192.0.2.10:56525/user")
    }
}

// MARK: - Client with a scripted connection

private final class ScriptedConnection: WebSocketConnection, @unchecked Sendable {
    private let lock = NSLock()
    private var incoming: [String]
    private(set) var sent: [String] = []

    init(incoming: [String]) { self.incoming = incoming }

    func send(_ text: String) async throws {
        lock.withLock { sent.append(text) }
    }

    func receive() async throws -> String {
        let next: String? = lock.withLock { incoming.isEmpty ? nil : incoming.removeFirst() }
        guard let next else { throw URLError(.networkConnectionLost) }
        return next
    }

    func close() {}
}

private struct ScriptedConnector: WebSocketConnector {
    let connection: ScriptedConnection
    func connect(to url: URL) async throws -> any WebSocketConnection { connection }
}

@Suite struct OspaClientTests {
    @Test func logsInAndDeliversCapturedSnapshot() async throws {
        let url = try #require(Bundle.module.url(forResource: "login_snapshot", withExtension: "json", subdirectory: "Fixtures"))
        struct Frame: Decodable { let data: String }
        let frames = try JSONDecoder().decode([Frame].self, from: Data(contentsOf: url)).map(\.data)

        let connection = ScriptedConnection(incoming: frames)
        let client = OspaClient(url: URL(string: "ws://192.0.2.10:56525/user")!,
                                connector: ScriptedConnector(connection: connection),
                                reconnectDelay: .seconds(60))

        var events: [OspaClient.Event] = []
        for await event in client.events() {
            events.append(event)
            if case .disconnected = event { break }
        }

        #expect(events.first == .connecting)
        #expect(events.contains(.connected))
        let states = events.compactMap { event -> PoolState? in
            if case .state(let state) = event { return state } else { return nil }
        }
        #expect(states.last?.datapoints.count == 77)
        #expect(connection.sent.count == 1)
        #expect(connection.sent.allSatisfy { !$0.contains("\"m_") })
    }

    @Test func stopsAfterAccessDenied() async {
        let connection = ScriptedConnection(incoming: [#"{"accessKey":"1"}"#, #"{"accessAllowed":false}"#])
        let client = OspaClient(url: URL(string: "ws://192.0.2.10:56525/user")!, password: "wrong",
                                connector: ScriptedConnector(connection: connection))
        var events: [OspaClient.Event] = []
        for await event in client.events() { events.append(event) }
        #expect(events == [.connecting, .accessDenied])
    }
}
