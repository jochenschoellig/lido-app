import Foundation
import Synchronization

/// A text-frame WebSocket connection. Abstracted so the client can be tested with a mock.
public protocol WebSocketConnection: Sendable {
    func send(_ text: String) async throws
    /// Returns the next text frame. Throws when the connection is closed.
    func receive() async throws -> String
    func close()
}

/// Opens connections. The default uses `URLSessionWebSocketTask`.
public protocol WebSocketConnector: Sendable {
    func connect(to url: URL) async throws -> any WebSocketConnection
}

/// Client for the controller: connects, logs in, sends heartbeats, merges state updates and
/// reconnects after errors. It only writes when the app calls `send(_:)` with an `OspaCommand`.
public final class OspaClient: Sendable {
    public enum SendError: Error, Equatable {
        /// There is no logged-in connection right now.
        case notConnected
    }

    public enum Event: Sendable, Equatable {
        case connecting
        case connected
        case state(PoolState)
        case accessDenied
        case disconnected(reason: String)
    }

    public let url: URL
    private let password: String
    private let connector: any WebSocketConnector
    private let reconnectDelay: Duration
    /// The connection after a successful login, used by `send(_:)`.
    private let loggedInConnection = Mutex<(any WebSocketConnection)?>(nil)

    public init(url: URL, password: String = "", connector: any WebSocketConnector = URLSessionConnector(),
                reconnectDelay: Duration = .seconds(3)) {
        self.url = url
        self.password = password
        self.connector = connector
        self.reconnectDelay = reconnectDelay
    }

    /// Connection events until the consuming task is cancelled. Reconnects automatically,
    /// except after `accessDenied` (a wrong password would otherwise be retried forever).
    public func events() -> AsyncStream<Event> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    continuation.yield(.connecting)
                    let denied = await runSession(continuation: continuation)
                    if denied || Task.isCancelled { break }
                    try? await Task.sleep(for: reconnectDelay)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Sends a command over the current connection. Throws `SendError.notConnected` while not logged in.
    /// The controller confirms a change by broadcasting the new value like any other state update.
    public func send(_ command: OspaCommand) async throws {
        guard let connection = loggedInConnection.withLock({ $0 }) else { throw SendError.notConnected }
        try await connection.send(command.frame)
    }

    /// Runs one connection. Returns `true` if the controller denied access.
    private func runSession(continuation: AsyncStream<Event>.Continuation) async -> Bool {
        let connection: any WebSocketConnection
        do {
            connection = try await connector.connect(to: url)
        } catch {
            continuation.yield(.disconnected(reason: error.localizedDescription))
            return false
        }
        defer {
            loggedInConnection.withLock { $0 = nil }
            connection.close()
        }

        var proto = OspaProtocol(password: password)
        let heartbeat = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: OspaProtocol.heartbeatInterval)
                if Task.isCancelled { break }
                try? await connection.send(OspaProtocol.heartbeat)
            }
        }
        defer { heartbeat.cancel() }

        do {
            while !Task.isCancelled {
                let text = try await connection.receive()
                let (replies, events) = proto.handle(text: text)
                for reply in replies { try await connection.send(reply) }
                for event in events {
                    switch event {
                    case .loggedIn:
                        loggedInConnection.withLock { $0 = connection }
                        continuation.yield(.connected)
                    case .accessDenied:
                        continuation.yield(.accessDenied)
                        return true
                    case .state(let state): continuation.yield(.state(state))
                    }
                }
            }
        } catch {
            continuation.yield(.disconnected(reason: error.localizedDescription))
        }
        return false
    }
}

// MARK: - URLSession implementation

public struct URLSessionConnector: WebSocketConnector {
    public init() {}

    public func connect(to url: URL) async throws -> any WebSocketConnection {
        let task = URLSession.shared.webSocketTask(with: url)
        task.resume()
        return URLSessionWebSocketConnection(task: task)
    }
}

final class URLSessionWebSocketConnection: WebSocketConnection, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) { self.task = task }

    func send(_ text: String) async throws {
        try await task.send(.string(text))
    }

    func receive() async throws -> String {
        switch try await task.receive() {
        case .string(let text): return text
        case .data(let data): return String(decoding: data, as: UTF8.self)
        @unknown default: return ""
        }
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}
