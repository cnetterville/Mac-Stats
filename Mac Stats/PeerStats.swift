//
//  PeerStats.swift
//  Mac Stats
//
//  Remote Macs: each copy of Mac Stats can share its own readings on the local
//  network and show the readings of the others.
//
//  Sharing is a tiny read-only HTTP service on a system-chosen port, advertised
//  over Bonjour as _macstats._tcp. It answers any request with this Mac's latest
//  readings as JSON and closes; it reads nothing from the request, and it only
//  answers addresses on private, link-local or loopback networks.
//
//  The dropdown browses for the service all the time (Bonjour is cheap) but
//  fetches readings only while the dropdown is open, every few seconds.
//
//  Both sides stay on the Mac's own Ethernet or Wi-Fi interface (en*): never a
//  VLAN, VPN tunnel or other virtual interface, so a Mac that is also on a
//  work VLAN or VPN neither advertises nor answers there.
//

import Foundation
import Network
import Combine
import SystemConfiguration

// MARK: - Readings

/// One Mac's readings, as shared on the network. Sizes are in GB, rates in
/// bytes per second, temperatures in °C. Zero means "not available".
struct PeerStats: Codable, Equatable {
    var version = 1
    var name: String
    var model: String
    var chip: String
    var osVersion: String
    var uptime: TimeInterval
    var cpu: Double
    var cpuHistory: [Double]
    var memoryUsedGB: Double
    var memoryTotalGB: Double
    /// "normal", "warning" or "critical".
    var memoryPressure: String
    var diskFreeGB: Double
    var diskTotalGB: Double
    var cpuTemperature: Double
    var watts: Double
    var fanRPM: Double
    var download: Double
    var upload: Double
    var sampledAt: Date

    var memoryPercent: Double { memoryTotalGB > 0 ? memoryUsedGB / memoryTotalGB * 100 : 0 }
    var diskPercent: Double { diskTotalGB > 0 ? (diskTotalGB - diskFreeGB) / diskTotalGB * 100 : 0 }

    /// This Mac's readings right now.
    static func current(from monitor: SystemMonitor) -> PeerStats {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        let fan = monitor.fanInfo
        let model = monitor.systemInfo.modelName
        return PeerStats(
            name: PeerStatsService.computerName,
            model: model == "Unknown" ? "" : model,
            chip: monitor.systemInfo.chipInfo,
            osVersion: "macOS \(version.majorVersion).\(version.minorVersion)\(patch)",
            uptime: monitor.systemInfo.uptime,
            cpu: monitor.cpuUsage,
            cpuHistory: Array(monitor.cpuHistory.suffix(30)),
            memoryUsedGB: monitor.memoryUsage.used,
            memoryTotalGB: monitor.memoryUsage.total,
            memoryPressure: monitor.memoryPressure.rawValue,
            diskFreeGB: monitor.diskUsage.free,
            diskTotalGB: monitor.diskUsage.total,
            cpuTemperature: monitor.cpuTemperature,
            watts: monitor.dcInPower > 0 ? monitor.dcInPower : monitor.powerConsumptionInfo.totalSystemPower,
            fanRPM: fan.isEstimate ? 0 : fan.rpm,
            download: monitor.networkUsage.download,
            upload: monitor.networkUsage.upload,
            sampledAt: Date())
    }
}

// MARK: - Service

/// Owns the sharing server and the browser, and keeps the shared readings current.
@MainActor
final class PeerStatsService {
    static let shared = PeerStatsService()
    nonisolated static let serviceType = "_macstats._tcp"

    let browser = PeerStatsBrowser()
    private let server = PeerStatsServer()
    private var cancellables = Set<AnyCancellable>()
    private var started = false
    private let pathMonitor = NWPathMonitor()
    /// The interface sharing and browsing use; nil until one is found.
    private var lanInterface: NWInterface?
    private var sharing = false

    /// Identifies this copy of Mac Stats in its Bonjour TXT record, so the
    /// browser can leave this Mac out of the list.
    static let installationID: String = {
        let key = "peerStatsInstallationID"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    /// The name in Sharing settings ("Curtis's Mac Pro"), else the host name.
    nonisolated static var computerName: String {
        if let name = SCDynamicStoreCopyComputerName(nil, nil) as String?, !name.isEmpty { return name }
        return Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }

    func start(monitor: SystemMonitor, preferences: PreferencesManager) {
        guard !started else { return }
        started = true

        monitor.didUpdate
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak monitor] _ in
                guard let self, let monitor else { return }
                self.server.update(PeerStats.current(from: monitor))
            }
            .store(in: &cancellables)
        server.update(PeerStats.current(from: monitor))

        preferences.$shareStatsOnNetwork
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] share in
                guard let self else { return }
                self.sharing = share
                self.restartServer()
            }
            .store(in: &cancellables)

        pathMonitor.pathUpdateHandler = { [weak self] path in
            let lan = Self.lanInterface(in: path)
            Task { @MainActor in self?.useInterface(lan) }
        }
        pathMonitor.start(queue: .main)
    }

    /// The preferred physical Ethernet or Wi-Fi interface. VLANs (vlan*),
    /// bridges, VPN tunnels (utun*) and the like are never chosen.
    nonisolated private static func lanInterface(in path: NWPath) -> NWInterface? {
        path.availableInterfaces.first { interface in
            (interface.type == .wiredEthernet || interface.type == .wifi) && interface.name.hasPrefix("en")
        }
    }

    private func useInterface(_ interface: NWInterface?) {
        guard interface?.name != lanInterface?.name else { return }
        lanInterface = interface
        restartServer()
        browser.stop()
        if let interface {
            browser.start(ownID: Self.installationID, interface: interface)
        }
    }

    private func restartServer() {
        server.stop()
        if sharing, let lanInterface {
            server.start(name: Self.computerName, id: Self.installationID, interface: lanInterface)
        }
    }
}

// MARK: - Server

/// Answers every connection with the latest readings as JSON, then closes it.
final class PeerStatsServer {
    private let queue = DispatchQueue(label: "PeerStatsServer")
    private let lock = NSLock()
    private var payload = Data("{}".utf8)
    private var listener: NWListener?

    func update(_ stats: PeerStats) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(stats) else { return }
        lock.lock()
        payload = data
        lock.unlock()
    }

    func start(name: String, id: String, interface: NWInterface) {
        queue.async { [self] in
            guard listener == nil else { return }
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = false
            parameters.requiredInterface = interface
            guard let listener = try? NWListener(using: parameters) else { return }
            listener.service = NWListener.Service(name: name, type: PeerStatsService.serviceType,
                                                  txtRecord: NWTXTRecord(["id": id, "v": "1"]))
            listener.newConnectionHandler = { [weak self] connection in
                self?.serve(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                if case .failed = state {
                    // Usually the network went away; try again in a while.
                    self?.queue.asyncAfter(deadline: .now() + 30) {
                        guard let self, self.listener === listener else { return }
                        self.listener = nil
                        listener.cancel()
                        self.start(name: name, id: id, interface: interface)
                    }
                }
            }
            self.listener = listener
            listener.start(queue: queue)
        }
    }

    func stop() {
        queue.async { [self] in
            listener?.cancel()
            listener = nil
        }
    }

    private func serve(_ connection: NWConnection) {
        guard Self.isLocal(connection.endpoint) else {
            connection.cancel()
            return
        }
        connection.start(queue: queue)
        // Never hold a connection open for long, whatever the other end does.
        queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] _, _, _, error in
            guard let self, error == nil else {
                connection.cancel()
                return
            }
            self.lock.lock()
            let body = self.payload
            self.lock.unlock()
            let header = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    /// Private (RFC 1918, CGNAT, ULA), link-local and loopback addresses only.
    static func isLocal(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address):
            return isLocal(ipv4: [UInt8](address.rawValue))
        case .ipv6(let address):
            let bytes = [UInt8](address.rawValue)
            guard bytes.count == 16 else { return false }
            if bytes[0..<10].allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
                return isLocal(ipv4: Array(bytes[12..<16]))          // IPv4-mapped
            }
            if bytes[0..<15].allSatisfy({ $0 == 0 }) && bytes[15] == 1 { return true } // ::1
            if bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80 { return true }             // fe80::/10
            return bytes[0] & 0xfe == 0xfc                                              // fc00::/7
        default:
            return false
        }
    }

    private static func isLocal(ipv4 bytes: [UInt8]) -> Bool {
        guard bytes.count == 4 else { return false }
        switch (bytes[0], bytes[1]) {
        case (10, _), (127, _): return true
        case (172, 16...31): return true
        case (192, 168): return true
        case (169, 254): return true
        case (100, 64...127): return true
        default: return false
        }
    }
}

// MARK: - Browser

/// Finds other Macs sharing their readings and, while watched, fetches them.
@MainActor
@Observable
final class PeerStatsBrowser {
    struct Peer: Identifiable {
        /// The Bonjour service name.
        let id: String
        var endpoint: NWEndpoint
        var stats: PeerStats?
        var lastSuccess: Date?
        var failures = 0

        var displayName: String { stats?.name ?? id }
        /// No answer for a while: shown dimmed rather than dropped, since Bonjour
        /// keeps advertising a Mac for a time after it sleeps.
        var isResponding: Bool {
            guard let lastSuccess else { return false }
            return failures < 3 && Date().timeIntervalSince(lastSuccess) < 20
        }
    }

    private(set) var peers: [Peer] = []

    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var ownID = ""
    @ObservationIgnored private var interface: NWInterface?
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    private static let pollInterval: Duration = .seconds(3)

    func start(ownID: String, interface: NWInterface) {
        guard browser == nil else { return }
        self.ownID = ownID
        self.interface = interface
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = false
        parameters.requiredInterface = interface
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: PeerStatsService.serviceType, domain: nil),
                                using: parameters)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in self?.apply(results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(30))
                    guard let self, let interface = self.interface, self.browser != nil else { return }
                    self.stop()
                    self.start(ownID: self.ownID, interface: interface)
                }
            }
        }
        self.browser = browser
        browser.start(queue: .main)
    }

    func stop() {
        browser?.cancel()
        browser = nil
        interface = nil
        peers = []
    }

    /// The dropdown calls these as it opens and closes; readings are only
    /// fetched while someone is looking.
    func beginWatching() {
        watchers += 1
        guard watchers == 1 else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pollOnce()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func endWatching() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        pollTask?.cancel()
        pollTask = nil
    }

    private func apply(_ results: Set<NWBrowser.Result>) {
        var found: [Peer] = []
        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint else { continue }
            if case .bonjour(let txt) = result.metadata, txt["id"] == ownID { continue }
            if let existing = peers.first(where: { $0.id == name }) {
                var peer = existing
                peer.endpoint = result.endpoint
                found.append(peer)
            } else {
                found.append(Peer(id: name, endpoint: result.endpoint))
            }
        }
        peers = found.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        if watchers > 0 { Task { await pollOnce() } }
    }

    private func pollOnce() async {
        let targets = peers.map { ($0.id, $0.endpoint) }
        let interface = self.interface
        await withTaskGroup(of: (String, PeerStats?).self) { group in
            for (id, endpoint) in targets {
                group.addTask { (id, try? await PeerStatsFetch.fetch(endpoint, interface: interface)) }
            }
            for await (id, stats) in group {
                guard let index = peers.firstIndex(where: { $0.id == id }) else { continue }
                if let stats {
                    peers[index].stats = stats
                    peers[index].lastSuccess = Date()
                    peers[index].failures = 0
                } else {
                    peers[index].failures += 1
                }
            }
        }
    }
}

// MARK: - Fetch

/// One request to a peer: connect, send a GET, read to the end, decode the JSON body.
enum PeerStatsFetch {
    enum FetchError: Error { case timedOut, badResponse }

    static func fetch(_ endpoint: NWEndpoint, interface: NWInterface? = nil,
                      timeout: TimeInterval = 4) async throws -> PeerStats {
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            let queue = DispatchQueue(label: "PeerStatsFetch")
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = false
            parameters.requiredInterface = interface
            let connection = NWConnection(to: endpoint, using: parameters)
            var finished = false
            var received = Data()

            func finish(_ result: Result<Data, Error>) {
                guard !finished else { return }
                finished = true
                connection.cancel()
                continuation.resume(with: result)
            }

            func readMore() {
                connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
                    if let data { received.append(data) }
                    if received.count > 256 * 1024 { return finish(.failure(FetchError.badResponse)) }
                    if isComplete { return finish(.success(received)) }
                    if let error { return finish(.failure(error)) }
                    readMore()
                }
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let request = "GET /stats HTTP/1.1\r\nHost: macstats\r\nConnection: close\r\n\r\n"
                    connection.send(content: Data(request.utf8), completion: .contentProcessed { error in
                        if let error { finish(.failure(error)) } else { readMore() }
                    })
                case .failed(let error):
                    finish(.failure(error))
                case .cancelled:
                    finish(.failure(FetchError.timedOut))
                default:
                    break
                }
            }
            queue.asyncAfter(deadline: .now() + timeout) { finish(.failure(FetchError.timedOut)) }
            connection.start(queue: queue)
        }

        guard let split = data.firstRange(of: Data("\r\n\r\n".utf8)),
              let status = String(data: data[..<split.lowerBound], encoding: .utf8),
              status.hasPrefix("HTTP/1.1 200") || status.hasPrefix("HTTP/1.0 200") else {
            throw FetchError.badResponse
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(PeerStats.self, from: data[split.upperBound...])
    }
}
