import Foundation
import Network
import Synchronization

/// Finds controllers in the local network without sending anything to them.
///
/// For every address of the device's own subnet it tries a TCP connection to the controller port. Where the port is
/// open, it opens the WebSocket and waits for the login challenge (`accessKey`) that a controller sends right after
/// connecting, then closes the connection. No login and no commands.
public enum ControllerDiscovery {
    /// An IPv4 subnet of a local interface, e.g. 192.168.1.23/24.
    public struct Subnet: Equatable, Sendable {
        public let address: UInt32
        public let prefixLength: Int

        public init(address: UInt32, prefixLength: Int) {
            self.address = address
            self.prefixLength = prefixLength
        }

        public init?(address: String, prefixLength: Int) {
            guard let value = ControllerDiscovery.parse(address) else { return nil }
            self.init(address: value, prefixLength: prefixLength)
        }
    }

    /// Largest number of addresses scanned per subnet. Bigger networks are scanned only around the own address
    /// (its /24), so a /16 does not mean 65 534 connection attempts.
    static let smallestScannedPrefix = 24

    /// Subnets of the active, private IPv4 interfaces (Wi-Fi, Ethernet), without loopback and VPN host routes.
    public static func localSubnets() -> [Subnet] {
        var result: [Subnet] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  let mask = entry.ifa_netmask else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let netmask = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let subnet = Subnet(address: ip, prefixLength: netmask.nonzeroBitCount)
            guard isPrivate(ip), (8...30).contains(subnet.prefixLength), !result.contains(subnet) else { continue }
            result.append(subnet)
        }
        return result
    }

    /// The addresses to try in a subnet: all hosts except the network, broadcast and own address. Subnets larger
    /// than /24 are limited to the /24 around the own address.
    public static func hosts(in subnet: Subnet) -> [String] {
        let prefix = max(subnet.prefixLength, smallestScannedPrefix)
        let mask: UInt32 = prefix == 0 ? 0 : ~UInt32(0) << UInt32(32 - prefix)
        let network = subnet.address & mask
        let broadcast = network | ~mask
        guard broadcast > network + 1 else { return [] }
        return ((network + 1)..<broadcast).filter { $0 != subnet.address }.map(format)
    }

    /// Addresses of controllers in the local subnets, each as soon as it is found. Ends when all addresses were tried.
    public static func scan(port: Int = OspaProtocol.defaultPort, concurrency: Int = 48,
                            connector: any WebSocketConnector = URLSessionConnector()) -> AsyncStream<String> {
        let candidates = localSubnets().flatMap(hosts(in:))
        return AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: String?.self) { group in
                    var next = 0
                    func probe(_ host: String) {
                        group.addTask {
                            guard await isPortOpen(host: host, port: port),
                                  await isController(host: host, port: port, connector: connector) else { return nil }
                            return host
                        }
                    }
                    while next < min(concurrency, candidates.count) {
                        probe(candidates[next])
                        next += 1
                    }
                    for await found in group {
                        if Task.isCancelled { break }
                        if let found { continuation.yield(found) }
                        if next < candidates.count {
                            probe(candidates[next])
                            next += 1
                        }
                    }
                    group.cancelAll()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Whether a TCP connection to the port succeeds within the timeout.
    public static func isPortOpen(host: String, port: Int, timeout: Duration = .milliseconds(1500)) async -> Bool {
        guard let endpointPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return false }
        let probe = PortProbe(connection: NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: .tcp))
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                probe.start(continuation)
                Task {
                    try? await Task.sleep(for: timeout)
                    probe.finish(false)
                }
            }
        } onCancel: {
            probe.finish(false)
        }
    }

    /// Whether a controller answers at the address: it sends the login challenge (`accessKey`) right after the
    /// WebSocket opens. Closes the connection without answering.
    public static func isController(host: String, port: Int = OspaProtocol.defaultPort,
                                    connector: any WebSocketConnector = URLSessionConnector(),
                                    timeout: Duration = .seconds(3)) async -> Bool {
        guard let url = OspaProtocol.url(host: host, port: port),
              let connection = try? await connector.connect(to: url) else { return false }
        defer { connection.close() }
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                guard let text = try? await connection.receive(),
                      let message = try? JSONDecoder().decode([String: DatapointValue].self, from: Data(text.utf8))
                else { return false }
                return message["accessKey"] != nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            connection.close()
            return first
        }
    }

    // MARK: - Helpers

    /// One TCP connection attempt that resumes its continuation exactly once.
    private final class PortProbe: Sendable {
        private let connection: NWConnection
        private let continuation = Mutex<CheckedContinuation<Bool, Never>?>(nil)

        init(connection: NWConnection) { self.connection = connection }

        func start(_ continuation: CheckedContinuation<Bool, Never>) {
            self.continuation.withLock { $0 = continuation }
            connection.stateUpdateHandler = { [self] state in
                switch state {
                case .ready: finish(true)
                case .failed, .waiting, .cancelled: finish(false)
                default: break
                }
            }
            connection.start(queue: .global(qos: .userInitiated))
        }

        func finish(_ open: Bool) {
            guard let continuation = continuation.withLock({ value in defer { value = nil }; return value }) else { return }
            connection.stateUpdateHandler = nil
            connection.cancel()
            continuation.resume(returning: open)
        }
    }

    static func parse(_ address: String) -> UInt32? {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false).map { UInt32($0) }
        guard parts.count == 4, parts.allSatisfy({ ($0 ?? 256) < 256 }) else { return nil }
        return parts.reduce(0) { $0 << 8 | $1! }
    }

    static func format(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String(address >> UInt32($0) & 0xFF) }.joined(separator: ".")
    }

    /// 10.0.0.0/8, 172.16.0.0/12 and 192.168.0.0/16.
    static func isPrivate(_ address: UInt32) -> Bool {
        address >> 24 == 10 || address >> 20 == 0xAC1 || address >> 16 == 0xC0A8
    }
}
