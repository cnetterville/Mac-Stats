//
//  PeerStats.swift
//  Mac Stats
//
//  Remote Macs: each copy of Mac Stats can share its own readings on the local
//  network and show the readings of the others.
//
//  Sharing is a tiny read-only HTTP service on a system-chosen port, advertised
//  over Bonjour as _macstats._tcp. It answers with this Mac's latest
//  readings as JSON and closes. It only answers addresses on private, link-local
//  or loopback networks, and only requests made the way Mac Stats makes them, so
//  a web page can't read it through a browser. What other Macs send is checked
//  and clamped before anything uses it. With a passcode set (PeerPasscode.swift)
//  requests must also prove they know it, and the readings are encrypted; this
//  Mac then takes readings only from Macs that have the passcode too.
//
//  The dropdown browses for the service all the time (Bonjour is cheap). Readings
//  are fetched every few seconds while the dropdown is open and once a minute
//  otherwise, which keeps the sidebar and the menu bar item current.
//
//  Macs on another network (over a VPN, say) are not found by Bonjour; their
//  addresses can be listed in Settings, and are tried on the service's usual port.
//
//  Sharing and Bonjour stay on the Mac's own Ethernet or Wi-Fi interface (en*): never a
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

    // Later additions. All optional, so older and newer copies read each other.
    /// The sharing copy's installation ID, to recognise the same Mac found twice.
    var id: String?
    /// Per-core usage, performance cores first.
    var cores: [Double]?
    var pCores: Int?
    var eCores: Int?
    /// 1, 5 and 15 minute load averages.
    var load: [Double]?
    var memoryAppGB: Double?
    var memoryWiredGB: Double?
    var memoryCompressedGB: Double?
    var memoryCachedGB: Double?
    var swapUsedGB: Double?
    /// Percent of one core.
    var topCPU: [PeerProcess]?
    /// Percent of installed memory.
    var topMemory: [PeerProcess]?
    var processCount: Int?
    var timeMachineConfigured: Bool?
    var timeMachineBackingUp: Bool?
    var lastBackup: Date?
    /// "Wi-Fi" or "Ethernet".
    var linkType: String?
    var ssid: String?
    var rssi: Int?
    var ip: String?
    /// Percent; nil on a Mac without a battery.
    var batteryLevel: Double?
    var batteryCharging: Bool?
    var batteryPluggedIn: Bool?
    var volumes: [PeerVolume]?
    var gpuTemperature: Double?
    var ssdTemperature: Double?

    var memoryPercent: Double { memoryTotalGB > 0 ? min(max(memoryUsedGB / memoryTotalGB * 100, 0), 100) : 0 }
    var diskPercent: Double { diskTotalGB > 0 ? min(max((diskTotalGB - diskFreeGB) / diskTotalGB * 100, 0), 100) : 0 }

    /// The same readings with every number inside a believable range and lists and
    /// names at a sensible length. They come from another computer, and a number too
    /// large for an Int would otherwise stop the app when it is formatted.
    func sanitized() -> PeerStats {
        func clamp(_ value: Double, _ top: Double, from bottom: Double = 0) -> Double {
            value.isFinite ? min(max(value, bottom), top) : 0
        }
        func text(_ value: String) -> String { String(value.prefix(80)) }
        func date(_ value: Date) -> Date? {
            let now = Date()
            return value.timeIntervalSince1970 >= 0 && value <= now.addingTimeInterval(86_400) ? value : nil
        }
        func processes(_ list: [PeerProcess]?, _ top: Double) -> [PeerProcess]? {
            list.map { $0.prefix(5).map { PeerProcess(name: text($0.name), value: clamp($0.value, top)) } }
        }
        let size = 1e9, temperature = 200.0
        var s = self
        s.name = text(name)
        s.model = text(model)
        s.chip = text(chip)
        s.osVersion = text(osVersion)
        s.uptime = clamp(uptime, 3.2e9)
        s.cpu = clamp(cpu, 100)
        s.cpuHistory = cpuHistory.suffix(30).map { clamp($0, 100) }
        s.memoryUsedGB = clamp(memoryUsedGB, size)
        s.memoryTotalGB = clamp(memoryTotalGB, size)
        s.memoryPressure = text(memoryPressure)
        s.diskFreeGB = clamp(diskFreeGB, size)
        s.diskTotalGB = clamp(diskTotalGB, size)
        s.cpuTemperature = clamp(cpuTemperature, temperature)
        s.watts = clamp(watts, 100_000)
        s.fanRPM = clamp(fanRPM, 100_000)
        s.download = clamp(download, 1e12)
        s.upload = clamp(upload, 1e12)
        s.sampledAt = date(sampledAt) ?? Date()
        s.id = id.map(text)
        s.cores = cores.map { $0.prefix(256).map { clamp($0, 100) } }
        s.pCores = pCores.map { min(max($0, 0), 256) }
        s.eCores = eCores.map { min(max($0, 0), 256) }
        s.load = load.map { $0.prefix(3).map { clamp($0, 100_000) } }
        s.memoryAppGB = memoryAppGB.map { clamp($0, size) }
        s.memoryWiredGB = memoryWiredGB.map { clamp($0, size) }
        s.memoryCompressedGB = memoryCompressedGB.map { clamp($0, size) }
        s.memoryCachedGB = memoryCachedGB.map { clamp($0, size) }
        s.swapUsedGB = swapUsedGB.map { clamp($0, size) }
        s.topCPU = processes(topCPU, 100_000)
        s.topMemory = processes(topMemory, 100)
        s.processCount = processCount.map { min(max($0, 0), 10_000_000) }
        s.lastBackup = lastBackup.flatMap(date)
        s.linkType = linkType.map(text)
        s.ssid = ssid.map(text)
        s.rssi = rssi.map { min(max($0, -200), 100) }
        s.ip = ip.map(text)
        s.batteryLevel = batteryLevel.map { clamp($0, 100) }
        s.volumes = volumes.map { $0.prefix(20).map {
            PeerVolume(name: text($0.name), totalGB: clamp($0.totalGB, size), freeGB: clamp($0.freeGB, size))
        } }
        s.gpuTemperature = gpuTemperature.map { clamp($0, temperature) }
        s.ssdTemperature = ssdTemperature.map { clamp($0, temperature) }
        return s
    }

    /// This Mac's readings right now.
    static func current(from monitor: SystemMonitor, linkIsWiFi: Bool? = nil) -> PeerStats {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        let fan = monitor.fanInfo
        let model = monitor.systemInfo.modelName
        var stats = PeerStats(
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

        stats.id = PeerStatsService.installationID
        stats.cores = monitor.cpuCoreUsages
        stats.pCores = monitor.pCoreCount
        stats.eCores = monitor.eCoreCount
        let load = monitor.cpuLoadAverages
        stats.load = [load.one, load.five, load.fifteen]
        let memory = monitor.memoryComposition
        stats.memoryAppGB = memory.app
        stats.memoryWiredGB = memory.wired
        stats.memoryCompressedGB = memory.compressed
        stats.memoryCachedGB = memory.cached
        stats.swapUsedGB = monitor.swapUsage.used
        stats.topCPU = monitor.topProcesses.prefix(5).map { PeerProcess(name: $0.name, value: $0.cpuUsage) }
        stats.topMemory = monitor.topMemoryProcesses.prefix(5).map { PeerProcess(name: $0.name, value: $0.memoryUsage) }
        stats.processCount = monitor.processCount
        stats.timeMachineConfigured = monitor.timeMachineInfo.isConfigured
        stats.timeMachineBackingUp = monitor.timeMachineInfo.isBackingUp
        stats.lastBackup = monitor.timeMachineInfo.lastBackupDate
        if let linkIsWiFi {
            stats.linkType = linkIsWiFi ? "Wi-Fi" : "Ethernet"
            if linkIsWiFi {
                let link = WiFiLink.current()
                if link.isConnected {
                    stats.ssid = link.ssid
                    stats.rssi = link.rssi
                }
            }
        }
        if !monitor.localIPAddress.isEmpty { stats.ip = monitor.localIPAddress }
        if monitor.batteryInfo.present {
            stats.batteryLevel = monitor.batteryInfo.chargeLevel
            stats.batteryCharging = monitor.batteryInfo.isCharging
            stats.batteryPluggedIn = monitor.batteryInfo.isPluggedIn
        }
        stats.volumes = PeerVolumes.shared.current()
        if monitor.gpuTemperature > 0 { stats.gpuTemperature = monitor.gpuTemperature }
        if monitor.ssdTemperature > 0 { stats.ssdTemperature = monitor.ssdTemperature }
        return stats
    }
}

struct PeerProcess: Codable, Equatable {
    var name: String
    var value: Double
}

struct PeerVolume: Codable, Equatable {
    var name: String
    var totalGB: Double
    var freeGB: Double

    var usedPercent: Double { totalGB > 0 ? min(max((totalGB - freeGB) / totalGB * 100, 0), 100) : 0 }
}

/// The Mac's local volumes, re-read at most once a minute and off the main thread.
final class PeerVolumes: @unchecked Sendable {
    static let shared = PeerVolumes()
    private let lock = NSLock()
    private var cached: [PeerVolume] = []
    private var lastRead = Date.distantPast
    private var reading = false

    func current() -> [PeerVolume] {
        lock.lock()
        defer { lock.unlock() }
        if !reading && Date().timeIntervalSince(lastRead) > 60 {
            reading = true
            DispatchQueue.global(qos: .utility).async { [self] in
                let volumes = Self.read()
                lock.lock()
                cached = volumes
                lastRead = Date()
                reading = false
                lock.unlock()
            }
        }
        return cached
    }

    private static func read() -> [PeerVolume] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeIsLocalKey,
                                      .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url -> PeerVolume? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.volumeIsLocal == true, values.volumeIsBrowsable != false,
                  let total = values.volumeTotalCapacity, total > 0 else { return nil }
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? Double(important) : Double(values.volumeAvailableCapacity ?? 0)
            return PeerVolume(name: values.volumeName ?? url.lastPathComponent,
                              totalGB: Double(total) / 1_000_000_000, freeGB: free / 1_000_000_000)
        }
    }
}

// MARK: - Service

/// Owns the sharing server and the browser, and keeps the shared readings current.
@MainActor
final class PeerStatsService {
    static let shared = PeerStatsService()
    nonisolated static let serviceType = "_macstats._tcp"
    /// The port sharing listens on when it is free, so a Mac on another network
    /// can be reached by address alone. Bonjour carries the real port either way.
    nonisolated static let preferredPort: UInt16 = 28765
    /// Fires on the main thread after every round of fetches, for the menu bar item.
    nonisolated(unsafe) static let peersDidChange = PassthroughSubject<Void, Never>()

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
    nonisolated static let installationID: String = {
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
        _ = PeerPasscode.shared     // Loads the saved passcode before anything is served.

        monitor.didUpdate
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak monitor] _ in
                guard let self, let monitor else { return }
                self.server.update(PeerStats.current(from: monitor, linkIsWiFi: self.linkIsWiFi))
            }
            .store(in: &cancellables)
        server.update(PeerStats.current(from: monitor, linkIsWiFi: linkIsWiFi))

        preferences.$remoteMacAddresses
            .removeDuplicates()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] text in
                self?.browser.setManualHosts(Self.parseAddresses(text))
            }
            .store(in: &cancellables)
        browser.setManualHosts(Self.parseAddresses(preferences.remoteMacAddresses))
        browser.startPolling(ownID: Self.installationID)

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

    private var linkIsWiFi: Bool? {
        lanInterface.map { $0.type == .wifi }
    }

    /// Addresses typed in Settings, separated by commas, spaces or new lines.
    nonisolated static func parseAddresses(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
            .map { String($0).lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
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

    /// Listens on the preferred port; if another program holds it, on any free one.
    func start(name: String, id: String, interface: NWInterface, anyPort: Bool = false) {
        queue.async { [self] in
            guard listener == nil else { return }
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = false
            parameters.requiredInterface = interface
            parameters.allowLocalEndpointReuse = true
            let port = anyPort ? NWEndpoint.Port.any : NWEndpoint.Port(rawValue: PeerStatsService.preferredPort) ?? .any
            guard let listener = try? NWListener(using: parameters, on: port) else { return }
            listener.service = NWListener.Service(name: name, type: PeerStatsService.serviceType,
                                                  txtRecord: NWTXTRecord(["id": id, "v": "1"]))
            listener.newConnectionHandler = { [weak self] connection in
                self?.serve(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                if case .failed(let error) = state {
                    // The preferred port is taken: use any port straight away.
                    // Otherwise the network probably went away; try again in a while.
                    var portTaken = false
                    if !anyPort, case .posix(let code) = error, code == .EADDRINUSE { portTaken = true }
                    self?.queue.asyncAfter(deadline: .now() + (portTaken ? 0.2 : 30)) {
                        guard let self, self.listener === listener else { return }
                        self.listener = nil
                        listener.cancel()
                        self.start(name: name, id: id, interface: interface, anyPort: portTaken)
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
        readRequest(connection, received: Data())
    }

    /// Collects the request's headers, which may arrive in pieces, then answers.
    private func readRequest(_ connection: NWConnection, received: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self, error == nil else {
                connection.cancel()
                return
            }
            let request = received + (data ?? Data())
            guard request.firstRange(of: Data("\r\n\r\n".utf8)) != nil else {
                if isComplete || request.count > 8192 {
                    connection.cancel()
                } else {
                    self.readRequest(connection, received: request)
                }
                return
            }
            let response: Data
            if let headers = Self.macStatsHeaders(in: request) {
                self.lock.lock()
                let body = self.payload
                self.lock.unlock()
                response = Self.answer(headers, with: body, keys: PeerPasscode.keys)
            } else {
                response = Self.refusal("403 Forbidden")
            }
            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private static func refusal(_ status: String) -> Data {
        Data("HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
    }

    /// The readings as they are without a passcode; with one, encrypted, and only
    /// for a request that proves it knows the passcode.
    private static func answer(_ headers: [String: String], with body: Data, keys: PeerKeys?) -> Data {
        var body = body
        var type = "Content-Type: application/json"
        if PeerPasscode.mustRefuse { return refusal("401 Unauthorized") }
        if let keys {
            guard let nonce = headers[PeerStatsFetch.nonceHeader].flatMap({ Data(base64Encoded: $0) }),
                  let proof = headers[PeerStatsFetch.proofHeader].flatMap({ Data(base64Encoded: $0) }),
                  keys.isValid(proof: proof, for: nonce),
                  let sealed = keys.seal(body, for: nonce) else { return refusal("401 Unauthorized") }
            body = sealed
            type = "Content-Type: application/octet-stream\r\n\(PeerStatsFetch.sealedHeader): 1"
        }
        return Data("HTTP/1.1 200 OK\r\n\(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".utf8) + body
    }

    /// The request's headers, or nil if it isn't from Mac Stats.
    /// PeerStatsFetch always sends "Host: macstats". A browser sends the address or
    /// name in its URL instead, even when a page's name has been pointed at this Mac
    /// (DNS rebinding), and adds Origin or Sec-Fetch headers of its own.
    private static func macStatsHeaders(in request: Data) -> [String: String]? {
        guard let end = request.firstRange(of: Data("\r\n\r\n".utf8)),
              let text = String(data: request[..<end.lowerBound], encoding: .utf8) else { return nil }
        let lines = text.components(separatedBy: "\r\n")
        guard lines[0].hasPrefix("GET ") else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let name = line[..<colon].lowercased()
            if name == "origin" || name.hasPrefix("sec-fetch-") || headers[name] != nil { return nil }
            headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return headers["host"]?.lowercased() == "macstats" ? headers : nil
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

/// Finds other Macs sharing their readings and fetches them: every few seconds
/// while the dropdown is open, once a minute otherwise.
@MainActor
@Observable
final class PeerStatsBrowser {
    struct Peer: Identifiable {
        /// The Bonjour service name, or "address:<host>" for one listed in Settings.
        let id: String
        var endpoint: NWEndpoint
        /// Listed by address in Settings rather than found by Bonjour.
        var isManual = false
        /// The installation ID from the Bonjour TXT record.
        var advertisedID: String?
        var stats: PeerStats?
        var lastSuccess: Date?
        var failures = 0
        enum Problem {
            /// It wants a passcode this Mac doesn't have.
            case refused
            /// This Mac has a passcode, and it answered without it.
            case unproven
        }
        /// It answered, but its readings can't be shown.
        var problem: Problem?

        var displayName: String {
            if let name = stats?.name { return name }
            return isManual ? String(id.dropFirst("address:".count)) : id
        }
        /// No answer several times running: shown dimmed rather than dropped, since
        /// Bonjour keeps advertising a Mac for a time after it sleeps.
        var isResponding: Bool { lastSuccess != nil && failures < 3 }

        /// Nothing it said before still stands.
        mutating func reject(_ problem: Problem) {
            stats = nil
            lastSuccess = nil
            failures += 1
            self.problem = problem
        }
    }

    /// The Macs to show. Leaves out this Mac and an address that turns
    /// out to be a Mac Bonjour already found.
    private(set) var peers: [Peer] = []

    @ObservationIgnored private var found: [Peer] = []
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var ownID = ""
    @ObservationIgnored private var interface: NWInterface?
    @ObservationIgnored private var watchers = 0
    /// Goes up when the passcode changes, to tell older answers apart.
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    private static let watchedInterval: Duration = .seconds(3)
    private static let idleInterval: Duration = .seconds(60)
    /// Debug snapshot runs list this Mac too, so there is always a Mac to draw.
    @ObservationIgnored var includesSelf = false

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

    /// Stops Bonjour browsing. Macs listed by address stay.
    func stop() {
        browser?.cancel()
        browser = nil
        interface = nil
        found.removeAll { !$0.isManual }
        publish()
    }

    /// The addresses listed in Settings: "host" or "host:port".
    func setManualHosts(_ hosts: [String]) {
        var manual: [Peer] = []
        for host in hosts {
            let id = "address:\(host)"
            guard let endpoint = Self.endpoint(for: host), !manual.contains(where: { $0.id == id }) else { continue }
            if var existing = found.first(where: { $0.id == id }) {
                existing.endpoint = endpoint
                manual.append(existing)
            } else {
                manual.append(Peer(id: id, endpoint: endpoint, isManual: true))
            }
        }
        found = found.filter { !$0.isManual } + manual
        publish()
        Task { await pollOnce() }
    }

    private static func endpoint(for text: String) -> NWEndpoint? {
        var host = text
        var port = PeerStatsService.preferredPort
        let parts = text.split(separator: ":")
        if parts.count == 2, let number = UInt16(parts[1]) {      // host:port (not a bare IPv6 address)
            host = String(parts[0])
            port = number
        }
        guard !host.isEmpty, let endpointPort = NWEndpoint.Port(rawValue: port) else { return nil }
        return .hostPort(host: NWEndpoint.Host(host), port: endpointPort)
    }

    /// Starts the fetch loop; it runs for the life of the app.
    func startPolling(ownID: String) {
        self.ownID = ownID
        restartPolling()
    }

    private func restartPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pollOnce()
                let watched = (self?.watchers ?? 0) > 0
                try? await Task.sleep(for: watched ? Self.watchedInterval : Self.idleInterval)
            }
        }
    }

    /// The dropdown calls these as it opens and closes; readings are fetched
    /// every few seconds while someone is looking.
    func beginWatching() {
        watchers += 1
        if watchers == 1 { restartPolling() }
    }

    func endWatching() {
        watchers = max(0, watchers - 1)
    }

    private func apply(_ results: Set<NWBrowser.Result>) {
        var bonjour: [Peer] = []
        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint else { continue }
            var advertisedID: String?
            if case .bonjour(let txt) = result.metadata { advertisedID = txt["id"] }
            if advertisedID == ownID && !includesSelf { continue }
            if var existing = found.first(where: { $0.id == name && !$0.isManual }) {
                existing.endpoint = result.endpoint
                existing.advertisedID = advertisedID
                bonjour.append(existing)
            } else {
                bonjour.append(Peer(id: name, endpoint: result.endpoint, advertisedID: advertisedID))
            }
        }
        found = bonjour + found.filter(\.isManual)
        publish()
        Task { await pollOnce() }
    }

    private func publish() {
        // With a passcode, only an ID that came with it counts; anyone can advertise one.
        let bonjour = found.filter { !$0.isManual }
        let trustsAdvertised = !PeerPasscode.isRequired
        func isSame(_ peer: Peer, _ id: String) -> Bool {
            peer.stats?.id == id || (trustsAdvertised && peer.advertisedID == id)
        }
        peers = found
            .filter { peer in
                guard peer.isManual, let id = peer.stats?.id else { return true }
                if id == ownID && !includesSelf { return false }
                // Of the two, show the one that is answering.
                return !bonjour.contains { isSame($0, id) && ($0.isResponding || !peer.isResponding) }
            }
            .sorted { a, b in
                // Macs that have answered first, then by name.
                if (a.stats != nil) != (b.stats != nil) { return a.stats != nil }
                return a.displayName.localizedStandardCompare(b.displayName) == .orderedAscending
            }
        PeerStatsService.peersDidChange.send()
    }

    /// After the passcode is set or removed. What was read under the old rule goes,
    /// including answers still on their way.
    func passcodeDidChange() {
        round += 1
        for index in found.indices {
            found[index].stats = nil
            found[index].lastSuccess = nil
            found[index].failures = 0
            found[index].problem = nil
        }
        publish()
        Task { await pollOnce() }
    }

    private func pollOnce() async {
        let targets = found.map { ($0.id, $0.endpoint, $0.isManual) }
        guard !targets.isEmpty else { return }
        let interface = self.interface
        let round = self.round
        await withTaskGroup(of: (String, Result<PeerStats, Error>).self) { group in
            for (id, endpoint, isManual) in targets {
                // An address may be reached over a VPN or another route, so only
                // Bonjour's own results are held to the LAN interface.
                group.addTask {
                    do {
                        return (id, .success(try await PeerStatsFetch.fetch(endpoint, interface: isManual ? nil : interface)))
                    } catch {
                        return (id, .failure(error))
                    }
                }
            }
            for await (id, result) in group {
                guard round == self.round, let index = found.firstIndex(where: { $0.id == id }) else { continue }
                switch result {
                case .success(let stats):
                    found[index].stats = stats
                    found[index].lastSuccess = Date()
                    found[index].failures = 0
                    found[index].problem = nil
                case .failure(PeerStatsFetch.FetchError.refused):
                    found[index].reject(.refused)
                case .failure(PeerStatsFetch.FetchError.unproven):
                    found[index].reject(.unproven)
                case .failure:
                    found[index].failures += 1
                }
            }
        }
        publish()
    }
}

// MARK: - Fetch

/// One request to a peer: connect, send a GET, read to the end, decode the JSON body.
enum PeerStatsFetch {
    enum FetchError: Error { case timedOut, badResponse, refused, unproven }
    // Lower case: the server looks headers up that way.
    static let nonceHeader = "x-macstats-nonce"
    static let proofHeader = "x-macstats-proof"
    static let sealedHeader = "x-macstats-sealed"

    static func fetch(_ endpoint: NWEndpoint, interface: NWInterface? = nil,
                      timeout: TimeInterval = 4) async throws -> PeerStats {
        let keys = PeerPasscode.keys
        let nonce = PeerKeys.newNonce()
        var request = "GET /stats HTTP/1.1\r\nHost: macstats\r\nConnection: close\r\n"
        if let keys {
            request += "\(nonceHeader): \(nonce.base64EncodedString())\r\n"
            request += "\(proofHeader): \(keys.proof(for: nonce).base64EncodedString())\r\n"
        }
        let message = Data((request + "\r\n").utf8)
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
                    connection.send(content: message, completion: .contentProcessed { error in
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
              let status = String(data: data[..<split.lowerBound], encoding: .utf8) else {
            throw FetchError.badResponse
        }
        if status.hasPrefix("HTTP/1.1 401") { throw FetchError.refused }
        guard status.hasPrefix("HTTP/1.1 200") || status.hasPrefix("HTTP/1.0 200") else { throw FetchError.badResponse }
        var body = Data(data[split.upperBound...])
        if status.lowercased().contains("\r\n\(sealedHeader): 1") {
            guard let opened = keys?.open(body, for: nonce) else { throw FetchError.refused }
            body = opened
        } else if PeerPasscode.isRequired {
            // Anyone could have sent this, under any name, so none of it is used.
            throw FetchError.unproven
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(PeerStats.self, from: body).sanitized()
    }
}
