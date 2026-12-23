//
//  OtherMacsView.swift
//  Mac Stats
//
//  The dropdown's Remote Macs section: one card per Mac that is running Mac
//  Stats with sharing on (see PeerStats.swift). Clicking a card opens that
//  Mac's details: cores, memory, processes, disks, network and sensors.
//

import SwiftUI

struct OtherMacsSectionView: View {
    let browser: PeerStatsBrowser
    /// The Mac whose details are open, by peer ID.
    @State private var selectedID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            if let peer = browser.peers.first(where: { $0.id == selectedID }) {
                PeerDetailView(peer: peer) { selectedID = nil }
            } else {
                ForEach(browser.peers) { peer in
                    Button {
                        if peer.stats != nil { selectedID = peer.id }
                    } label: {
                        PeerCard(peer: peer)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows this Mac’s details")
                }
                Text("Macs running Mac Stats with sharing on appear here. Add Macs on other networks in Settings › General.")
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Spacing.xs)
            }
        }
        .padding(Theme.Spacing.lg)
        #if DEBUG
        .onAppear {
            if DebugSnapshots.showsRemoteMacDetail {
                selectedID = browser.peers.first { $0.stats?.cores != nil }?.id
            }
        }
        #endif
    }
}

/// The sidebar style's Remote Macs section: every Mac in the same few lines, split
/// by hairlines, with nothing coloured unless a reading is past its level.
struct SidebarRemoteMacsPane: View {
    @EnvironmentObject var preferences: PreferencesManager
    let height: CGFloat
    let browser: PeerStatsBrowser
    @State private var selectedID: String?

    var body: some View {
        SidebarPane(height: height) {
            if let peer = browser.peers.first(where: { $0.id == selectedID }) {
                PeerDetailView(peer: peer, isPlain: true) { selectedID = nil }
            } else {
                list
            }
        }
        #if DEBUG
        .onAppear {
            if DebugSnapshots.showsRemoteMacDetail {
                selectedID = browser.peers.first { $0.stats?.cores != nil }?.id
            }
        }
        #endif
    }

    @ViewBuilder
    private var list: some View {
        let answering = browser.peers.filter { $0.isResponding && $0.stats != nil }
        let count = browser.peers.count
        SidebarHeader(name: "Remote Macs", value: "\(answering.count)",
                      unit: answering.count == count ? "answering" : "of \(count) answering",
                      facts: comparison(answering))
        VStack(spacing: 0) {
            ForEach(browser.peers) { peer in
                Divider()
                Button {
                    if peer.stats != nil { selectedID = peer.id }
                } label: {
                    row(peer)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows this Mac’s details")
            }
        }
    }

    private func comparison(_ peers: [PeerStatsBrowser.Peer]) -> [SidebarFact] {
        guard peers.count > 1 else { return [] }
        var facts: [SidebarFact] = []
        if let busiest = peers.max(by: { ($0.stats?.cpu ?? 0) < ($1.stats?.cpu ?? 0) }) {
            facts.append(SidebarFact(label: "Busiest", value: busiest.displayName))
        }
        if let hottest = peers.max(by: { ($0.stats?.cpuTemperature ?? 0) < ($1.stats?.cpuTemperature ?? 0) }),
           (hottest.stats?.cpuTemperature ?? 0) > 0 {
            facts.append(SidebarFact(label: "Hottest", value: hottest.displayName))
        }
        return facts
    }

    private func row(_ peer: PeerStatsBrowser.Peer) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(peer.displayName)
                    .font(.system(size: SidebarMetrics.nameSize, weight: .semibold))
                Spacer(minLength: 8)
                Text(state(peer))
                    .font(.system(size: SidebarMetrics.detailSize))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if peer.stats != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            if let stats = peer.stats {
                HStack(alignment: .bottom, spacing: 14) {
                    ZStack {
                        TileSparkline(data: stats.cpuHistory, domain: trendDomain(stats))
                            .fill(SidebarMetrics.level.opacity(0.2))
                        TileSparkline(data: stats.cpuHistory, domain: trendDomain(stats), closed: false)
                            .stroke(SidebarMetrics.level, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    }
                    .frame(width: 96, height: 24)
                    .accessibilityHidden(true)
                    let levels = preferences.thresholds
                    meter("CPU", stats.cpu, StatColorScale.status(stats.cpu, levels.cpu))
                    meter("Mem", stats.memoryPercent, PeerFormat.memoryStatus(stats, levels))
                    meter("Disk", stats.diskPercent, StatColorScale.status(stats.diskPercent, levels.disk))
                }
                Text(detail(stats))
                    .font(.system(size: SidebarMetrics.detailSize))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .opacity(peer.stats == nil || peer.isResponding ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }

    private func state(_ peer: PeerStatsBrowser.Peer) -> String {
        if let problem = peer.problem { return PeerFormat.note(problem) }
        guard let stats = peer.stats else { return peer.failures > 2 ? "Not answering" : "Connecting…" }
        return peer.isResponding ? PeerFormat.upTime(peer, stats) : "Not answering"
    }

    /// From zero, and never stretching a quiet Mac's trend past a quarter of the scale.
    private func trendDomain(_ stats: PeerStats) -> ClosedRange<Double> {
        0...max(stats.cpuHistory.max() ?? 0, 40)
    }

    private func detail(_ stats: PeerStats) -> String {
        [stats.cpuTemperature > 0 ? PeerFormat.temperature(stats.cpuTemperature, preferences) : nil,
         PeerFormat.link(stats), PeerFormat.battery(stats) ?? PeerFormat.backup(stats),
         // Says why the memory reading is coloured when its percentage looks ordinary.
         ["", "normal"].contains(stats.memoryPressure) ? nil : "memory pressure high"]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func meter(_ label: String, _ percent: Double, _ status: StatStatus) -> some View {
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(label)
                    .font(.system(size: SidebarMetrics.detailSize))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(String(format: "%.0f%%", percent))
                    .font(.system(size: SidebarMetrics.detailSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(SidebarMetrics.alert(status) ?? Color.primary)
            }
            Capsule()
                .fill(SidebarMetrics.track)
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(SidebarMetrics.alert(status) ?? SidebarMetrics.level)
                            .frame(width: proxy.size.width * min(max(percent / 100, 0), 1))
                    }
                }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Formatting

@MainActor
private enum PeerFormat {
    static func uptime(_ seconds: TimeInterval) -> String {
        let t = Int(seconds)
        let d = t / 86400, h = (t % 86400) / 3600, m = (t % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    /// For a Mac whose readings can't be shown.
    static func note(_ problem: PeerStatsBrowser.Peer.Problem) -> String {
        switch problem {
        case .needsPasscode: return PeerPasscode.shared.isSet ? "Passcode doesn’t match" : "Needs a passcode (Settings)"
        case .lostPasscode:  return "Answered without the passcode"
        }
    }

    /// "Up 3d 2h", after "Not protected" for a Mac that answers without the passcode.
    static func upTime(_ peer: PeerStatsBrowser.Peer, _ stats: PeerStats) -> String {
        (peer.isUnprotected ? "Not protected · " : "") + "Up \(uptime(stats.uptime))"
    }

    static func ago(_ date: Date) -> String {
        let t = max(0, Int(Date().timeIntervalSince(date)))
        if t < 90 { return "just now" }
        if t < 3600 { return "\(t / 60)m ago" }
        if t < 86400 { return "\(t / 3600)h ago" }
        return "\(t / 86400)d ago"
    }

    static func temperature(_ celsius: Double, _ preferences: PreferencesManager) -> String {
        preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    static func rate(_ bytesPerSecond: Double, _ preferences: PreferencesManager) -> String {
        let unit: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
        let value = NetworkFormatter.formatNetworkValue(bytesPerSecond, unitType: unit, autoScale: preferences.autoScaleNetwork)
        return "\(value.value) \(value.unit)"
    }

    static func gigabytes(_ value: Double) -> String {
        if value >= 1000 { return String(format: "%.1f TB", value / 1000) }
        return String(format: value >= 10 ? "%.0f GB" : "%.1f GB", value)
    }

    /// "Backup 2h ago", "Backing up", or nil when Time Machine isn't set up.
    static func backup(_ stats: PeerStats) -> String? {
        if stats.timeMachineBackingUp == true { return "Backing up" }
        if let date = stats.lastBackup { return "Backup \(ago(date))" }
        return stats.timeMachineConfigured == true ? "No backup yet" : nil
    }

    /// "Wi-Fi Paco-Rudy" or "Ethernet".
    static func link(_ stats: PeerStats) -> String? {
        guard let type = stats.linkType else { return nil }
        if let ssid = stats.ssid, !ssid.isEmpty { return "\(type) \(ssid)" }
        return type
    }

    static func battery(_ stats: PeerStats) -> String? {
        guard let level = stats.batteryLevel else { return nil }
        let state = stats.batteryCharging == true ? ", charging" : ""
        return String(format: "Battery %.0f%%", level) + state
    }

    static func memoryStatus(_ stats: PeerStats, _ thresholds: StatThresholds) -> StatStatus {
        switch stats.memoryPressure {
        case "critical": return .critical
        case "warning":  return .warning
        default:         return StatColorScale.status(stats.memoryPercent, thresholds.memory)
        }
    }

    /// The sidebar style's colours: blue unless the reading is past its level.
    static func plainColor(_ status: StatStatus) -> Color {
        SidebarMetrics.alert(status) ?? SidebarMetrics.level
    }

    /// Memory follows the remote Mac's own pressure reading when it is raised.
    static func memoryColor(_ stats: PeerStats) -> Color {
        switch stats.memoryPressure {
        case "critical": return .red
        case "warning":  return .orange
        default:         return StatColorScale.memory(stats.memoryPercent)
        }
    }
}

/// A label, a percentage and a thin bar, with a line of detail below.
private struct PeerMeter: View {
    let label: String
    let percent: Double
    let color: Color
    let detail: String
    /// The number's colour when it differs from the bar's.
    var numberColor: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(String(format: "%.0f%%", percent))
                    .font(.system(size: Theme.FontSize.body, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(numberColor ?? color)
            }
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(color)
                            .frame(width: proxy.size.width * min(max(percent / 100, 0), 1))
                    }
                }
            Text(detail)
                .font(.system(size: Theme.FontSize.caption))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// CPU use in large type beside its recent trend.
private struct PeerCPUTrend: View {
    let stats: PeerStats
    var isPlain = false

    private var status: StatStatus { StatColorScale.status(stats.cpu, StatColorScale.thresholds.cpu) }
    private var color: Color { isPlain ? PeerFormat.plainColor(status) : StatColorScale.cpu(stats.cpu) }

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 0) {
                Text("CPU")
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(String(format: "%.0f%%", stats.cpu))
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isPlain && status == .normal ? Color.primary : color)
            }
            .frame(width: 64, alignment: .leading)
            if stats.cpuHistory.count >= 2 {
                TileSparkline(data: stats.cpuHistory)
                    .fill(color.opacity(isPlain ? 0.2 : 0.12))
                    .overlay(
                        TileSparkline(data: stats.cpuHistory, closed: false)
                            .stroke(color.opacity(isPlain ? 1 : 0.8),
                                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    )
                    .frame(height: 30)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Card

private struct PeerCard: View {
    @EnvironmentObject var preferences: PreferencesManager
    let peer: PeerStatsBrowser.Peer

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header
            if let stats = peer.stats {
                readings(stats)
            }
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .opacity(peer.stats == nil || peer.isResponding ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(peer.displayName)
                    .font(.system(size: Theme.FontSize.headline, weight: .semibold))
                    .lineLimit(1)
                if let stats = peer.stats {
                    Text([stats.model, stats.osVersion].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Spacing.sm)
            Group {
                if let problem = peer.problem {
                    Text(PeerFormat.note(problem))
                } else if peer.stats == nil {
                    Text(peer.failures > 2 ? "Not responding" : "Connecting…")
                } else if !peer.isResponding {
                    Text("Not responding")
                } else if let stats = peer.stats {
                    Text(PeerFormat.upTime(peer, stats))
                        .monospacedDigit()
                }
            }
            .font(.system(size: Theme.FontSize.caption))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            if peer.stats != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func readings(_ stats: PeerStats) -> some View {
        PeerCPUTrend(stats: stats)

        HStack(spacing: Theme.Spacing.md) {
            PeerMeter(label: "Memory", percent: stats.memoryPercent, color: PeerFormat.memoryColor(stats),
                      detail: String(format: "%.0f of %.0f GB", stats.memoryUsedGB, stats.memoryTotalGB))
            PeerMeter(label: "Disk", percent: stats.diskPercent, color: StatColorScale.disk(stats.diskPercent),
                      detail: String(format: "%.0f GB free", stats.diskFreeGB))
        }

        VStack(alignment: .leading, spacing: 3) {
            if let top = stats.topCPU, !top.isEmpty {
                line("Top: " + top.prefix(3).map { "\($0.name) \(String(format: "%.0f%%", $0.value))" }.joined(separator: " · "))
            }
            line(sensorReadings(stats).joined(separator: "  ·  "))
            let about = [PeerFormat.backup(stats), PeerFormat.link(stats), stats.ip, PeerFormat.battery(stats)].compactMap { $0 }
            if !about.isEmpty {
                line(about.joined(separator: "  ·  "))
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.system(size: Theme.FontSize.caption))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private func sensorReadings(_ stats: PeerStats) -> [String] {
        var parts: [String] = []
        if stats.cpuTemperature > 0 { parts.append(PeerFormat.temperature(stats.cpuTemperature, preferences)) }
        if stats.watts > 0 { parts.append(String(format: "%.0f W", stats.watts)) }
        if stats.fanRPM > 0 { parts.append(String(format: "%.0f rpm", stats.fanRPM)) }
        parts.append("↓ \(PeerFormat.rate(stats.download, preferences))  ↑ \(PeerFormat.rate(stats.upload, preferences))")
        return parts
    }
}

// MARK: - Details

private struct PeerDetailView: View {
    @EnvironmentObject var preferences: PreferencesManager
    let peer: PeerStatsBrowser.Peer
    /// Hairlines between the groups instead of cards, for the sidebar style.
    var isPlain = false
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header
            if let stats = peer.stats {
                cpu(stats)
                memory(stats)
                if let volumes = stats.volumes, !volumes.isEmpty {
                    disks(volumes)
                }
                about(stats)
            }
        }
        .opacity(peer.isResponding ? 1 : 0.55)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Button(action: close) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Remote Macs")
                        .font(.system(size: Theme.FontSize.body, weight: .medium))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(peer.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    if let stats = peer.stats {
                        Text([stats.model, stats.chip == "Unknown" ? "" : stats.chip, stats.osVersion]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Theme.Spacing.sm)
                if let stats = peer.stats {
                    Text(peer.isResponding ? PeerFormat.upTime(peer, stats) : "Not responding")
                        .font(.system(size: Theme.FontSize.caption))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, isPlain ? 0 : Theme.Spacing.xs)
    }

    @ViewBuilder
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        let group = VStack(alignment: .leading, spacing: Theme.Spacing.md, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
        if isPlain {
            Divider()
            group
        } else {
            group
                .padding(Theme.Spacing.md)
                .background(CardBackground())
        }
    }

    private func title(_ text: String, trailing: String = "") -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.system(size: Theme.FontSize.label, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: Theme.Spacing.sm)
            Text(trailing)
                .font(.system(size: Theme.FontSize.caption))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: CPU

    private func cpu(_ stats: PeerStats) -> some View {
        card {
            PeerCPUTrend(stats: stats, isPlain: isPlain)
            if let cores = stats.cores, !cores.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    title(coreTitle(stats, count: cores.count), trailing: loadText(stats))
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(cores.enumerated()), id: \.offset) { _, usage in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(Color.primary.opacity(0.1))
                                .overlay(alignment: .bottom) {
                                    GeometryReader { proxy in
                                        VStack(spacing: 0) {
                                            Spacer(minLength: 0)
                                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                .fill(isPlain ? SidebarMetrics.level : StatColorScale.cpu(usage))
                                                .frame(height: max(2, proxy.size.height * min(max(usage / 100, 0), 1)))
                                        }
                                    }
                                }
                                .frame(maxWidth: 18)
                        }
                    }
                    .frame(height: 28)
                    .accessibilityHidden(true)
                }
            }
            if let top = stats.topCPU, !top.isEmpty {
                processList("Top Processes", top) { String(format: "%.1f%%", $0) }
            }
        }
    }

    private func coreTitle(_ stats: PeerStats, count: Int) -> String {
        if let p = stats.pCores, let e = stats.eCores, p > 0, e > 0 {
            return "\(count) Cores (\(p)P + \(e)E)"
        }
        return "\(count) Cores"
    }

    private func loadText(_ stats: PeerStats) -> String {
        guard let load = stats.load, load.count == 3 else { return "" }
        return String(format: "Load %.2f  %.2f  %.2f", load[0], load[1], load[2])
    }

    private func processList(_ heading: String, _ processes: [PeerProcess], value: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title(heading)
            ForEach(Array(processes.enumerated()), id: \.offset) { _, process in
                HStack(alignment: .firstTextBaseline) {
                    Text(process.name)
                        .font(.system(size: Theme.FontSize.body))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Theme.Spacing.sm)
                    Text(value(process.value))
                        .font(.system(size: Theme.FontSize.body))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Memory

    private func memory(_ stats: PeerStats) -> some View {
        card {
            let status = PeerFormat.memoryStatus(stats, StatColorScale.thresholds)
            PeerMeter(label: "Memory", percent: stats.memoryPercent,
                      color: isPlain ? PeerFormat.plainColor(status) : PeerFormat.memoryColor(stats),
                      detail: String(format: "%.1f of %.0f GB used", stats.memoryUsedGB, stats.memoryTotalGB)
                        + (stats.memoryPressure == "normal" ? "" : " · pressure \(stats.memoryPressure)"),
                      numberColor: isPlain && status == .normal ? .primary : nil)
            let parts: [(String, Double?)] = [("App", stats.memoryAppGB), ("Wired", stats.memoryWiredGB),
                                              ("Compressed", stats.memoryCompressedGB), ("Cached", stats.memoryCachedGB),
                                              ("Swap", stats.swapUsedGB)]
            let known = parts.compactMap { name, value in value.map { (name, $0) } }
            if !known.isEmpty {
                HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                    ForEach(known, id: \.0) { name, value in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name)
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(PeerFormat.gigabytes(value))
                                .font(.system(size: Theme.FontSize.body, weight: .medium))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if let top = stats.topMemory, !top.isEmpty {
                processList("Top Processes", top) { PeerFormat.gigabytes($0 / 100 * stats.memoryTotalGB) }
            }
        }
    }

    // MARK: Disks

    private func disks(_ volumes: [PeerVolume]) -> some View {
        card {
            ForEach(Array(volumes.enumerated()), id: \.offset) { _, volume in
                let status = StatColorScale.status(volume.usedPercent, StatColorScale.thresholds.disk)
                PeerMeter(label: volume.name, percent: volume.usedPercent,
                          color: isPlain ? PeerFormat.plainColor(status) : StatColorScale.disk(volume.usedPercent),
                          detail: "\(PeerFormat.gigabytes(volume.freeGB)) free of \(PeerFormat.gigabytes(volume.totalGB))",
                          numberColor: isPlain && status == .normal ? .primary : nil)
            }
        }
    }

    // MARK: Network, sensors, backup

    private func about(_ stats: PeerStats) -> some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                row("Network", [PeerFormat.link(stats), stats.rssi.map { "\($0) dBm" }, stats.ip]
                    .compactMap { $0 }.joined(separator: " · "))
                row("Traffic", "↓ \(PeerFormat.rate(stats.download, preferences))   ↑ \(PeerFormat.rate(stats.upload, preferences))")
                row("Temperature", temperatures(stats))
                row("Power", [stats.watts > 0 ? String(format: "%.0f W", stats.watts) : nil,
                              stats.fanRPM > 0 ? String(format: "fans %.0f rpm", stats.fanRPM) : nil,
                              PeerFormat.battery(stats)].compactMap { $0 }.joined(separator: " · "))
                row("Time Machine", PeerFormat.backup(stats).map { $0.replacingOccurrences(of: "Backup ", with: "Last backup ") }
                    ?? (stats.timeMachineConfigured == nil ? "" : "Not set up"))
                row("Processes", stats.processCount.map { "\($0)" } ?? "")
            }
        }
    }

    private func temperatures(_ stats: PeerStats) -> String {
        var parts: [String] = []
        if stats.cpuTemperature > 0 { parts.append("CPU \(PeerFormat.temperature(stats.cpuTemperature, preferences))") }
        if let gpu = stats.gpuTemperature { parts.append("GPU \(PeerFormat.temperature(gpu, preferences))") }
        if let ssd = stats.ssdTemperature { parts.append("SSD \(PeerFormat.temperature(ssd, preferences))") }
        return parts.joined(separator: " · ")
    }

    /// A label and its value; nothing at all when the remote Mac didn't send one.
    @ViewBuilder
    private func row(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: Theme.FontSize.body))
                    .foregroundStyle(.secondary)
                Spacer(minLength: Theme.Spacing.md)
                Text(value)
                    .font(.system(size: Theme.FontSize.body))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}
