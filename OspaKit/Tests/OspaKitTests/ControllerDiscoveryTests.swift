import Foundation
import Testing
@testable import OspaKit

struct ControllerDiscoveryTests {
    @Test func hostsOfASlash24LeaveOutNetworkBroadcastAndOwnAddress() {
        let hosts = ControllerDiscovery.hosts(in: .init(address: "192.0.2.23", prefixLength: 24)!)
        #expect(hosts.count == 253)
        #expect(hosts.first == "192.0.2.1")
        #expect(hosts.last == "192.0.2.254")
        #expect(!hosts.contains("192.0.2.23"))
    }

    @Test func largeSubnetsAreLimitedToTheOwnSlash24() {
        let hosts = ControllerDiscovery.hosts(in: .init(address: "10.1.7.40", prefixLength: 16)!)
        #expect(hosts.count == 253)
        #expect(hosts.first == "10.1.7.1")
    }

    @Test func smallSubnets() {
        #expect(ControllerDiscovery.hosts(in: .init(address: "192.168.5.9", prefixLength: 29)!)
            == ["192.168.5.10", "192.168.5.11", "192.168.5.12", "192.168.5.13", "192.168.5.14"])
    }

    @Test func parsesAndFormatsAddresses() {
        #expect(ControllerDiscovery.parse("192.0.2.10").map(ControllerDiscovery.format) == "192.0.2.10")
        #expect(ControllerDiscovery.parse("192.0.2") == nil)
        #expect(ControllerDiscovery.parse("192.0.2.300") == nil)
        #expect(ControllerDiscovery.isPrivate(ControllerDiscovery.parse("172.20.1.1")!))
        #expect(!ControllerDiscovery.isPrivate(ControllerDiscovery.parse("8.8.8.8")!))
    }

    @Test func recognisesTheLoginChallenge() async {
        #expect(await ControllerDiscovery.isController(host: "192.0.2.10", connector: FirstFrame(#"{"accessKey":"848874177"}"#)))
        #expect(await !ControllerDiscovery.isController(host: "192.0.2.10", connector: FirstFrame(#"{"hello":1}"#)))
        #expect(await !ControllerDiscovery.isController(host: "192.0.2.10", connector: FirstFrame("<html>")))
    }

    @Test func silentServersTimeOut() async {
        #expect(await !ControllerDiscovery.isController(host: "192.0.2.10", connector: FirstFrame(nil), timeout: .milliseconds(100)))
    }
}

/// Answers with one frame, or never.
private struct FirstFrame: WebSocketConnector {
    let text: String?
    init(_ text: String?) { self.text = text }

    func connect(to url: URL) async throws -> any WebSocketConnection { Connection(text: text) }

    final class Connection: WebSocketConnection, @unchecked Sendable {
        let text: String?
        private(set) var sent: [String] = []
        init(text: String?) { self.text = text }
        func send(_ text: String) async throws { sent.append(text) }
        func receive() async throws -> String {
            guard let text else {
                try await Task.sleep(for: .seconds(60))
                throw CancellationError()
            }
            return text
        }
        func close() {}
    }
}
