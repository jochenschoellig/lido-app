import Foundation
import Testing
@testable import OspaKit

@Suite struct OspaCommandTests {
    @Test func targetTemperatureFrameLooksLikeTheWebApp() {
        // The web app sends `JSON.stringify({"m_TempSoll_1": value})`.
        #expect(OspaCommand.setTargetTemperature(28).frame == #"{"m_TempSoll_1":28}"#)
        #expect(OspaCommand.setTargetTemperature(28.2).frame == #"{"m_TempSoll_1":28.2}"#)
        #expect(OspaCommand.setTargetTemperature(3).frame == #"{"m_TempSoll_1":3}"#)
    }

    @Test func targetTemperatureIsClampedAndRoundedToTheStep() {
        #expect(OspaCommand.normalizedTargetTemperature(28.29) == 28.2)
        #expect(OspaCommand.normalizedTargetTemperature(28.31) == 28.4)
        #expect(OspaCommand.normalizedTargetTemperature(27.8 + 0.2 + 0.2) == 28.2)
        #expect(OspaCommand.normalizedTargetTemperature(1) == 3)
        #expect(OspaCommand.normalizedTargetTemperature(40) == 38)
        #expect(OspaCommand.setTargetTemperature(99).frame == #"{"m_TempSoll_1":38}"#)
    }
}

/// Delivers scripted frames, then waits like an idle controller until the session is cancelled.
private final class IdleAfterScriptConnection: WebSocketConnection, @unchecked Sendable {
    private let lock = NSLock()
    private var incoming: [String]
    private var sentFrames: [String] = []
    var sent: [String] { lock.withLock { sentFrames } }

    init(incoming: [String]) { self.incoming = incoming }

    func send(_ text: String) async throws { lock.withLock { sentFrames.append(text) } }

    func receive() async throws -> String {
        if let next = lock.withLock({ incoming.isEmpty ? nil : incoming.removeFirst() }) { return next }
        try await Task.sleep(for: .seconds(60))
        throw URLError(.networkConnectionLost)
    }

    func close() {}
}

private struct FixedConnector: WebSocketConnector {
    let connection: IdleAfterScriptConnection
    func connect(to url: URL) async throws -> any WebSocketConnection { connection }
}

@Suite struct OspaClientSendTests {
    @Test func sendsOnlyWhileLoggedIn() async throws {
        let connection = IdleAfterScriptConnection(incoming: [#"{"accessKey":"1"}"#, #"{"accessAllowed":true}"#])
        let client = OspaClient(url: URL(string: "ws://192.0.2.10:56525/user")!,
                                connector: FixedConnector(connection: connection))

        await #expect(throws: OspaClient.SendError.notConnected) {
            try await client.send(.setTargetTemperature(28))
        }

        for await event in client.events() where event == .connected {
            try await client.send(.setTargetTemperature(28.2))
            break
        }

        #expect(connection.sent == [#"{"accessKeyBack":"356a192b7913b04c54574d18c28d46e6395428ab"}"#, #"{"m_TempSoll_1":28.2}"#])
        // Ending the stream closes the connection (asynchronously); afterwards nothing can be sent.
        var closed = false
        for _ in 0..<100 where !closed {
            do { try await client.send(.setTargetTemperature(28)); try await Task.sleep(for: .milliseconds(10)) }
            catch { closed = error as? OspaClient.SendError == .notConnected }
        }
        #expect(closed)
    }
}
