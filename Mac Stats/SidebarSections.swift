//
//  SidebarSections.swift
//  Mac Stats
//
//  The sidebar style's detail pane. Every section is laid out the same way, so
//  the eye finds things in one place whichever section is open: the reading in
//  large type with two facts beside it, a chart, what the reading is made of,
//  what is using it, and a row of smaller facts along the bottom.
//
//  Blue is the only colour for levels. Orange and red mean a reading is past its
//  warning or critical level and are used for nothing else.
//

import SwiftUI

enum SidebarMetrics {
    static let railWidth: CGFloat = 176
    static let paneWidth: CGFloat = 444
    static let paneInset: CGFloat = 22
    static let nameSize: CGFloat = 13
    static let detailSize: CGFloat = 12

    static let level = Color.blue
    static let levelDeep = Color(red: 0.13, green: 0.35, blue: 0.66)
    static let neutral = Color.gray
    static let track = Color.primary.opacity(0.13)

    /// Seven sections (a laptop with remote Macs) need a little more height.
    static func paneHeight(sections: Int) -> CGFloat { sections > 6 ? 606 : 548 }

    /// Orange and red past the warning and critical levels, otherwise nil.
    static func alert(_ status: StatStatus) -> Color? {
        switch status {
        case .normal:   return nil
        case .warning:  return .orange
        case .critical: return .red
        }
    }
}

// MARK: - Formatting

@MainActor
enum SidebarFormat {
    static func temperature(_ celsius: Double, _ preferences: PreferencesManager) -> String {
        guard celsius > 0 else { return "–" }
        return preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    static func temperatureStatus(_ celsius: Double, _ profile: MacThermalProfile) -> StatStatus {
        celsius >= profile.tempRed ? .critical : celsius >= profile.tempOrange ? .warning : .normal
    }

    static func gigabytes(_ value: Double) -> String {
        if value < 0.05 { return "0 GB" }
        if value >= 1000 { return String(format: "%.2f TB", value / 1000) }
        return String(format: value >= 100 ? "%.0f GB" : "%.1f GB", value)
    }

    static func rate(_ bytesPerSecond: Double, _ preferences: PreferencesManager) -> (value: String, unit: String) {
        NetworkFormatter.formatNetworkValue(bytesPerSecond, unitType: preferences.networkUnit == .bits ? .bits : .bytes,
                                            autoScale: preferences.autoScaleNetwork)
    }

    static func rateText(_ bytesPerSecond: Double, _ preferences: PreferencesManager) -> String {
        let rate = rate(bytesPerSecond, preferences)
        return "\(rate.value) \(rate.unit)"
    }

    /// Two rates in one unit, taken from the larger, so the unit is written once.
    static func ratePair(_ a: Double, _ b: Double, _ preferences: PreferencesManager) -> (a: String, b: String, unit: String) {
        let larger = rate(max(a, b), preferences)
        guard preferences.autoScaleNetwork, max(a, b) > 0, let shown = Double(larger.value), shown > 0 else {
            return (rate(a, preferences).value, rate(b, preferences).value, larger.unit)
        }
        func scaled(_ value: Double) -> String {
            value == max(a, b) ? larger.value : String(format: "%.1f", value / max(a, b) * shown)
        }
        return (scaled(a), scaled(b), larger.unit)
    }

    /// Bytes per second from a disk or a process.
    static func throughput(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1_000_000_000 { return String(format: "%.1f GB/s", bytesPerSecond / 1_000_000_000) }
        if bytesPerSecond >= 1_000_000 { return String(format: "%.1f MB/s", bytesPerSecond / 1_000_000) }
        return String(format: "%.0f KB/s", bytesPerSecond / 1_000)
    }

    static func bytes(_ bytes: Double) -> String {
        if bytes >= 1_000_000_000_000 { return String(format: "%.1f TB", bytes / 1_000_000_000_000) }
        if bytes >= 1_000_000_000 { return String(format: "%.1f GB", bytes / 1_000_000_000) }
        return String(format: "%.0f MB", bytes / 1_000_000)
    }

    static func ago(_ date: Date) -> String {
        let t = max(0, Int(Date().timeIntervalSince(date)))
        if t < 90 { return "just now" }
        if t < 3600 { return "\(t / 60)m ago" }
        if t < 86400 { return "\(t / 3600)h ago" }
        return "\(t / 86400)d ago"
    }

    static func minutes(_ minutes: Double) -> String {
        let m = Int(minutes)
        return m < 60 ? "\(m)m" : "\(m / 60)h \(m % 60)m"
    }

    /// "4 at 539 rpm", "539 rpm", or nil without a fan reading.
    static func fans(_ fan: FanInfo) -> String? {
        guard !fan.isEstimate else { return nil }
        if fan.speeds.count > 1 {
            return "\(fan.speeds.count) at \(fan.speeds.reduce(0, +) / fan.speeds.count) rpm"
        }
        let rpm = fan.speeds.first.map(Double.init) ?? fan.rpm
        return rpm > 0 ? String(format: "%.0f rpm", rpm) : nil
    }

    static func gigahertz(_ mhz: Double) -> String {
        mhz >= 1000 ? String(format: "%.2f GHz", mhz / 1000) : String(format: "%.0f MHz", mhz)
    }

    /// The next 1, 2 or 5 above the data, for a chart scale that doesn't jitter.
    static func niceTop(_ peak: Double) -> Double {
        guard peak > 0 else { return 1 }
        let magnitude = pow(10, floor(log10(peak)))
        return [1, 2, 5, 10].map { $0 * magnitude }.first { $0 >= peak } ?? 10 * magnitude
    }
}

// MARK: - Shared pieces

struct SidebarFact: Identifiable {
    var id: String { label }
    let label: String
    let value: String
    var status: StatStatus = .normal
}

/// The frame every section shares. `footer` sits at the bottom of the pane and
/// only scrolls away when the content above it needs more room.
struct SidebarPane<Content: View>: View {
    let height: CGFloat
    var footer: [SidebarFact] = []
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                content()
                if !footer.isEmpty {
                    Spacer(minLength: 0)
                    VStack(spacing: 10) {
                        Divider()
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(footer.enumerated()), id: \.element.id) { index, fact in
                                if index > 0 { Spacer(minLength: 0) }
                                SidebarStackedFact(fact: fact)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, SidebarMetrics.paneInset)
            .padding(.top, 18)
            .padding(.bottom, 16)
            .frame(minHeight: height, alignment: .top)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: SidebarMetrics.paneWidth, height: height)
    }
}

/// A small label with its value below.
struct SidebarStackedFact: View {
    let fact: SidebarFact

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(fact.label)
                .font(.system(size: SidebarMetrics.detailSize))
                .foregroundStyle(.secondary)
            Text(fact.value)
                .font(.system(size: SidebarMetrics.nameSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(SidebarMetrics.alert(fact.status) ?? Color.primary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// The section's reading in large type, with two facts at the right.
struct SidebarHeader: View {
    let name: String
    let value: String
    let unit: String
    var status: StatStatus = .normal
    var facts: [SidebarFact] = []

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(size: SidebarMetrics.detailSize))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.system(size: 38, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.easeInOut(duration: 0.3), value: value)
                    Text(unit)
                        .font(.system(size: 18, weight: .semibold))
                }
                .foregroundStyle(SidebarMetrics.alert(status) ?? Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach(facts) { fact in
                    GridRow {
                        Text(fact.label)
                            .font(.system(size: SidebarMetrics.detailSize))
                            .foregroundStyle(.secondary)
                        Text(fact.value)
                            .font(.system(size: SidebarMetrics.nameSize, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(SidebarMetrics.alert(fact.status) ?? Color.primary)
                    }
                    .lineLimit(1)
                }
            }
            .padding(.bottom, 6)
        }
    }
}

/// A label on the left and, when there is something to say, one on the right.
struct SidebarCaption: View {
    let title: String
    var trailing = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 8)
            Text(trailing).monospacedDigit()
        }
        .font(.system(size: SidebarMetrics.detailSize))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// The section's chart: recent readings, with a second series dashed behind the
/// first. Metrics kept in the history log switch to the last hour on a click.
struct SidebarChart: View {
    var title = "Recent"
    let data: [Double]
    var second: [Double] = []
    let top: Double
    let scale: (Double) -> String
    var metric: HistoryMetric?
    /// Where the log's reading differs from the live one.
    var hourTitle = "Last hour"
    /// For readings with no recent history of their own (battery).
    var hourOnly = false

    @Environment(StatsHistoryLogger.self) private var statsHistory
    @EnvironmentObject private var preferences: PreferencesManager
    @State private var wantsHour = false
    @State private var hourValues: [Double] = []
    @State private var isHovering = false

    private var showsHour: Bool { metric != nil && (wantsHour || hourOnly) }
    private var shown: [Double] { showsHour ? hourValues : data }
    private var shownTop: Double {
        guard showsHour, metric?.isPercent != true else { return top }
        return max(top, SidebarFormat.niceTop(hourValues.max() ?? 0))
    }

    var body: some View {
        Button {
            if metric != nil && !hourOnly { wantsHour.toggle() }
        } label: {
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(showsHour ? hourTitle : title)
                    if metric != nil && !hourOnly {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 9))
                            .opacity(isHovering ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 8)
                    Text(scale(shownTop)).monospacedDigit()
                }
                .font(.system(size: SidebarMetrics.detailSize))
                .foregroundStyle(.secondary)
                .lineLimit(1)

                plot.frame(height: 84)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(metric != nil && !hourOnly)
        .onHover { isHovering = $0 }
        .help(showsHour ? "Click to show recent readings" : "Click to show the last hour")
        .accessibilityLabel(showsHour ? "Last hour chart" : "\(title) chart")
        .accessibilityValue(shown.last.map { "Latest \(scale($0)), scale tops out at \(scale(shownTop))" } ?? "No data yet")
        #if DEBUG
        .onAppear { if DebugSnapshots.showsSidebarExtras { wantsHour = true } }
        #endif
        // Loads when the hour is asked for, and again as each minute's sample is logged.
        .task(id: showsHour ? statsHistory.rowCount : -1) {
            guard showsHour else { return }
            await loadLastHour()
        }
    }

    private var plot: some View {
        let domain = 0...max(shownTop, 0.0001)
        return ZStack {
            VStack(spacing: 0) {
                hairline
                Spacer(minLength: 0)
                // Would run through the "Collecting" note.
                hairline.opacity(shown.count >= 2 ? 1 : 0)
                Spacer(minLength: 0)
                hairline
            }
            if shown.count >= 2 {
                TileSparkline(data: shown, domain: domain)
                    .fill(SidebarMetrics.level.opacity(0.2))
                if !showsHour && second.count >= 2 {
                    TileSparkline(data: second, domain: domain, closed: false)
                        .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3, 4]))
                }
                TileSparkline(data: shown, domain: domain, closed: false)
                    .stroke(SidebarMetrics.level, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            } else {
                Text(showsHour ? "Collecting history, one sample a minute" : "Collecting readings")
                    .font(.system(size: SidebarMetrics.detailSize))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hairline: some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
    }

    private func loadLastHour() async {
        guard let metric else { return }
        let url = statsHistory.fileURL
        // Up to two weeks of CSV, so it is parsed off the main thread.
        let samples = await Task.detached(priority: .userInitiated) {
            let cutoff = Date().addingTimeInterval(-3_600)
            return HistoryStore.load(from: url).filter { $0.date >= cutoff }
        }.value
        hourValues = samples.compactMap { metric.value(in: $0, unit: preferences.temperatureUnit) }
    }
}

/// One bar split into its parts, with each part's value below.
struct SidebarSegments: View {
    struct Part: Identifiable {
        var id: String { name }
        let name: String
        let amount: Double
        let value: String
        let color: Color
    }

    let title: String
    let parts: [Part]

    private var total: Double { max(parts.reduce(0) { $0 + max($1.amount, 0) }, 0.0001) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            SidebarCaption(title: title)
            GeometryReader { proxy in
                let room = proxy.size.width - CGFloat(max(parts.count - 1, 0)) * 2
                HStack(spacing: 2) {
                    ForEach(parts) { part in
                        Rectangle()
                            .fill(part.color)
                            .frame(width: max(room * CGFloat(max(part.amount, 0) / total), 0))
                    }
                }
            }
            .frame(height: 16)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    if index > 0 { Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(part.color)
                                .frame(width: 8, height: 8)
                            Text(part.name).foregroundStyle(.secondary)
                        }
                        Text(part.value)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                    .font(.system(size: SidebarMetrics.detailSize))
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// A name, a level bar and a value: processes, drives and devices.
struct SidebarBarRow: View {
    let name: String
    let fraction: Double
    let value: String
    var status: StatStatus = .normal

    var body: some View {
        HStack(spacing: 12) {
            Text(name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Capsule()
                .fill(SidebarMetrics.track)
                .frame(width: 84, height: 4)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(SidebarMetrics.alert(status) ?? SidebarMetrics.level)
                        .frame(width: 84 * min(max(fraction, 0), 1))
                }
                .accessibilityHidden(true)
            Text(value)
                .monospacedDigit()
                .lineLimit(1)
                .frame(minWidth: 70, alignment: .trailing)
        }
        .font(.system(size: SidebarMetrics.nameSize))
        .frame(height: 24)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct SidebarProcess: Identifiable {
    let id: Int32
    let name: String
    let fraction: Double
    let value: String
}

/// The five top processes, and for sections with more to show, a button that
/// puts it in the same place instead of making the pane longer.
struct SidebarUsers<Other: View>: View {
    let title: String
    let processes: [SidebarProcess]
    let empty: String
    var otherTitle: String?
    @ViewBuilder var other: () -> Other

    @State private var showsOther = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(showsOther ? (otherTitle ?? "") : title)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                if let otherTitle {
                    Button(showsOther ? "Show apps" : otherTitle) { showsOther.toggle() }
                        .buttonStyle(.plain)
                        .foregroundStyle(SidebarMetrics.level)
                }
            }
            .font(.system(size: SidebarMetrics.detailSize))
            .lineLimit(1)

            if showsOther {
                other()
            } else if processes.isEmpty {
                Text(empty)
                    .font(.system(size: SidebarMetrics.nameSize))
                    .foregroundStyle(.secondary)
                    .frame(height: 24)
            } else {
                ForEach(processes) { process in
                    SidebarBarRow(name: process.name, fraction: process.fraction, value: process.value)
                        .processActions(pid: process.id, name: process.name)
                }
            }
        }
        #if DEBUG
        .onChange(of: otherTitle != nil, initial: true) { _, isAvailable in
            if DebugSnapshots.showsSidebarExtras && isAvailable { showsOther = true }
        }
        #endif
    }
}

extension SidebarUsers where Other == EmptyView {
    init(title: String, processes: [SidebarProcess], empty: String) {
        self.init(title: title, processes: processes, empty: empty, otherTitle: nil) { EmptyView() }
    }
}

/// A name and a value on one line, for the readings behind a section's button.
struct SidebarValueRow: View {
    let name: String
    let value: String
    var status: StatStatus = .normal

    var body: some View {
        HStack(spacing: 12) {
            Text(name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Text(value)
                .monospacedDigit()
                .foregroundStyle(SidebarMetrics.alert(status) ?? Color.primary)
                .lineLimit(1)
        }
        .font(.system(size: SidebarMetrics.nameSize))
        .frame(height: 24)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - CPU

struct SidebarCPUPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    let height: CGFloat
    let extras: PerformanceExtrasMonitor

    var body: some View {
        let load = systemMonitor.cpuLoadAverages
        SidebarPane(height: height, footer: footer) {
            SidebarHeader(name: "CPU", value: String(format: "%.0f", systemMonitor.cpuUsage), unit: "%",
                          status: StatColorScale.status(systemMonitor.cpuUsage, preferences.thresholds.cpu),
                          facts: [
                            SidebarFact(label: "Load", value: String(format: "%.2f · %.2f · %.2f", load.one, load.five, load.fifteen)),
                            SidebarFact(label: "Pressure", value: systemMonitor.fanInfo.thermalPressure, status: pressureStatus)
                          ])
                .help("Load is averaged over 1, 5 and 15 minutes")
            SidebarChart(data: systemMonitor.cpuHistory, top: 100, scale: { String(format: "%.0f%%", $0) }, metric: .cpu)
            if !systemMonitor.cpuCoreUsages.isEmpty { cores }
            SidebarUsers(title: "Using the most CPU",
                         processes: systemMonitor.topProcesses.prefix(5).map {
                             SidebarProcess(id: $0.pid, name: $0.name, fraction: $0.cpuUsage / 100,
                                            value: String(format: "%.1f%%", $0.cpuUsage))
                         },
                         empty: "Looking at processes",
                         otherTitle: hasClocks ? "GPU and clock speeds" : extras.gpuUtilization != nil ? "GPU" : nil) { gpuAndClocks }
        }
        .onAppear { extras.start() }
        .onDisappear { extras.stop() }
    }

    private var pressureStatus: StatStatus {
        let pressure = systemMonitor.fanInfo.thermalPressure.lowercased()
        if ["nominal", "normal", "moderate", "fair"].contains(where: pressure.contains) { return .normal }
        return pressure.contains("heavy") || pressure.contains("serious") ? .warning : .critical
    }

    private var footer: [SidebarFact] {
        var facts = [SidebarFact(label: "Temperature",
                                 value: SidebarFormat.temperature(systemMonitor.cpuTemperature, preferences),
                                 status: SidebarFormat.temperatureStatus(systemMonitor.cpuTemperature, systemMonitor.thermalProfile))]
        if let fans = SidebarFormat.fans(systemMonitor.fanInfo) { facts.append(SidebarFact(label: "Fans", value: fans)) }
        facts.append(SidebarFact(label: "Processes", value: systemMonitor.processCount.formatted()))
        facts.append(SidebarFact(label: "Threads", value: systemMonitor.threadCount.formatted()))
        return facts
    }

    private var cores: some View {
        let usages = systemMonitor.cpuCoreUsages
        let performance = systemMonitor.pCoreCount
        let isSplit = performance > 0 && performance < usages.count
        return VStack(alignment: .leading, spacing: 7) {
            SidebarCaption(title: isSplit ? "\(performance) performance cores" : "\(usages.count) cores",
                           trailing: isSplit ? "\(usages.count - performance) efficiency cores" : "")
            HStack(alignment: .bottom, spacing: usages.count > 16 ? 4 : 6) {
                ForEach(Array(usages.enumerated()), id: \.offset) { index, usage in
                    if isSplit && index == performance { Color.clear.frame(width: 4) }
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(SidebarMetrics.level)
                            .frame(height: max(1.5, proxy.size.height * min(max(usage / 100, 0), 1)))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .background(SidebarMetrics.track)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    .help(String(format: "Core %d: %.0f%%", index + 1, usage))
                }
            }
            .frame(height: 50)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Core use")
            .accessibilityValue(usages.map { String(format: "%.0f%%", $0) }.joined(separator: ", "))
        }
    }

    private var hasClocks: Bool { extras.frequencySupported && extras.clusterFrequency != nil }

    @ViewBuilder
    private var gpuAndClocks: some View {
        if let gpu = extras.gpuUtilization {
            SidebarBarRow(name: hasClocks ? "GPU" : "In use", fraction: gpu / 100, value: String(format: "%.0f%%", gpu))
            if extras.gpuHistory.count >= 2 {
                ZStack {
                    TileSparkline(data: extras.gpuHistory, domain: 0...100)
                        .fill(SidebarMetrics.level.opacity(0.2))
                    TileSparkline(data: extras.gpuHistory, domain: 0...100, closed: false)
                        .stroke(SidebarMetrics.level, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 40)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
                .padding(.vertical, 4)
                .accessibilityHidden(true)
            }
        }
        if systemMonitor.gpuTemperature > 0 {
            SidebarValueRow(name: "GPU temperature",
                            value: SidebarFormat.temperature(systemMonitor.gpuTemperature, preferences),
                            status: SidebarFormat.temperatureStatus(systemMonitor.gpuTemperature, systemMonitor.thermalProfile))
        }
        if extras.frequencySupported, let clocks = extras.clusterFrequency {
            SidebarBarRow(name: "Performance cores", fraction: clocks.pCoreMaxMHz > 0 ? clocks.pCoreMHz / clocks.pCoreMaxMHz : 0,
                          value: SidebarFormat.gigahertz(clocks.pCoreMHz))
            SidebarBarRow(name: "Efficiency cores", fraction: clocks.eCoreMaxMHz > 0 ? clocks.eCoreMHz / clocks.eCoreMaxMHz : 0,
                          value: SidebarFormat.gigahertz(clocks.eCoreMHz))
        }
    }
}

// MARK: - Memory

struct SidebarMemoryPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    let height: CGFloat

    var body: some View {
        let memory = systemMonitor.memoryUsage
        let percent = memory.total > 0 ? memory.used / memory.total * 100 : 0
        let parts = systemMonitor.memoryComposition
        let largest = systemMonitor.topMemoryProcesses.first?.memoryUsage ?? 1
        SidebarPane(height: height, footer: [
            SidebarFact(label: "Used", value: SidebarFormat.gigabytes(memory.used)),
            SidebarFact(label: "Available", value: SidebarFormat.gigabytes(max(memory.total - memory.used, 0))),
            SidebarFact(label: "Installed", value: SidebarFormat.gigabytes(memory.total))
        ]) {
            SidebarHeader(name: "Memory", value: String(format: "%.0f", percent), unit: "%",
                          status: StatColorScale.status(percent, preferences.thresholds.memory),
                          facts: [
                            SidebarFact(label: "Pressure", value: systemMonitor.memoryPressure.rawValue.capitalized, status: pressureStatus),
                            SidebarFact(label: "Swap", value: SidebarFormat.gigabytes(systemMonitor.swapUsage.used))
                          ])
            SidebarChart(data: systemMonitor.memoryHistory, top: 100, scale: { String(format: "%.0f%%", $0) }, metric: .memory)
            SidebarSegments(title: "What it holds, of \(SidebarFormat.gigabytes(memory.total))", parts: [
                part("App", parts.app, SidebarMetrics.level),
                part("Wired", parts.wired, SidebarMetrics.levelDeep),
                part("Compressed", parts.compressed, Color.primary),
                part("Cached", parts.cached, SidebarMetrics.neutral),
                part("Free", parts.free, SidebarMetrics.track)
            ])
            SidebarUsers(title: "Using the most memory",
                         processes: systemMonitor.topMemoryProcesses.prefix(5).map {
                             SidebarProcess(id: $0.pid, name: $0.name, fraction: $0.memoryUsage / max(largest, 0.001),
                                            value: SidebarFormat.gigabytes($0.memoryUsage / 100 * memory.total))
                         },
                         empty: "Looking at processes")
        }
    }

    private var pressureStatus: StatStatus {
        switch systemMonitor.memoryPressure {
        case .normal:   return .normal
        case .warning:  return .warning
        case .critical: return .critical
        }
    }

    private func part(_ name: String, _ amount: Double, _ color: Color) -> SidebarSegments.Part {
        SidebarSegments.Part(name: name, amount: amount, value: SidebarFormat.gigabytes(amount), color: color)
    }
}

// MARK: - Network

struct SidebarNetworkPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    @EnvironmentObject private var externalIPManager: ExternalIPManager
    @EnvironmentObject private var wifiManager: WiFiManager
    @StateObject private var wifiSwitcher = WiFiNetworkSwitcher()
    let height: CGFloat

    private var wifi: WiFiInfo { wifiManager.wifiInfo }

    var body: some View {
        let down = SidebarFormat.rate(systemMonitor.networkUsage.download, preferences)
        let largest = systemMonitor.topNetworkProcesses.map(\.totalUsage).max() ?? 1
        SidebarPane(height: height, footer: footer) {
            SidebarHeader(name: "Network, down", value: down.value, unit: down.unit, facts: [
                SidebarFact(label: "Up", value: SidebarFormat.rateText(systemMonitor.networkUsage.upload, preferences)),
                SidebarFact(label: "This session", value: "↓ \(SidebarFormat.bytes(systemMonitor.sessionBytesDownloaded))  ↑ \(SidebarFormat.bytes(systemMonitor.sessionBytesUploaded))")
            ])
            SidebarChart(title: "Down solid, up dashed", data: systemMonitor.downloadHistory,
                         second: systemMonitor.uploadHistory, top: chartTop, scale: scaleText)
            connection
            SidebarUsers(title: "Using the most network",
                         processes: systemMonitor.topNetworkProcesses.prefix(5).map {
                             SidebarProcess(id: $0.pid, name: $0.name, fraction: $0.totalUsage / max(largest, 0.001),
                                            value: SidebarFormat.rateText($0.totalUsage, preferences))
                         },
                         empty: "Looking at processes",
                         otherTitle: wifi.isWiFiEnabled ? "Change Wi-Fi network" : nil) {
                WiFiNetworkPicker(switcher: wifiSwitcher, startsExpanded: true, showsHeader: false)
                    .padding(.top, 4)
            }
        }
        .onAppear {
            systemMonitor.networkProcessesViewerDidAppear()
            connectWiFiSwitcher()
        }
        .onDisappear { systemMonitor.networkProcessesViewerDidDisappear() }
    }

    /// The readings here come from WiFiManager; refresh it once a join settles.
    private func connectWiFiSwitcher() {
        wifiSwitcher.onConnectionChanged = { [weak wifiManager] in
            wifiManager?.refreshWiFiInfo()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                wifiManager?.refreshWiFiInfo()
            }
        }
    }

    /// In bytes per second, but rounded up in the unit on show so the label is a round number.
    private var chartTop: Double {
        let peak = max(systemMonitor.downloadHistory.max() ?? 0, systemMonitor.uploadHistory.max() ?? 0, 1_250)
        let factor: Double = preferences.networkUnit == .bits ? 8 : 1
        return SidebarFormat.niceTop(peak * factor) / factor
    }

    private func scaleText(_ value: Double) -> String {
        SidebarFormat.rateText(value, preferences).replacingOccurrences(of: ".0 ", with: " ")
    }

    private var connection: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
            GridRow {
                SidebarStackedFact(fact: SidebarFact(label: wifiTitle, value: wifiName))
                    .frame(maxWidth: .infinity, alignment: .leading)
                SidebarStackedFact(fact: SidebarFact(label: "Signal", value: wifiSignal))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GridRow {
                address("Local address", systemMonitor.localIPAddress, missing: "None")
                HStack(alignment: .bottom, spacing: 6) {
                    address("External address", externalIPManager.externalIP,
                            missing: externalIPManager.isLoading ? "Checking" : "Not available")
                    Button { externalIPManager.refreshExternalIP() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(externalIPManager.isLoading)
                    .help("Check the external address again")
                    .accessibilityLabel("Check the external address again")
                }
            }
        }
    }

    private func address(_ label: String, _ value: String, missing: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: SidebarMetrics.detailSize))
                .foregroundStyle(.secondary)
            Group {
                if value.isEmpty {
                    Text(missing).foregroundStyle(.secondary)
                } else {
                    CopyableValue(value: value, name: label) { Text(value).monospacedDigit() }
                }
            }
            .font(.system(size: SidebarMetrics.nameSize, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var wifiTitle: String {
        guard wifi.isConnected else { return "Wi-Fi" }
        let parts = [wifi.wifiStandard.isEmpty ? "Wi-Fi" : wifi.wifiStandard, wifi.band]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var wifiName: String {
        if !wifi.isWiFiEnabled { return "Off" }
        if !wifi.isConnected { return "Not connected" }
        return wifi.networkName.isEmpty ? "Connected" : wifi.networkName
    }

    private var wifiSignal: String {
        guard wifi.isConnected else { return "–" }
        let speed = wifiManager.formattedLinkSpeed()
        return ["\(wifi.signalStrength) dBm", speed].filter { !$0.isEmpty }.joined(separator: " · ")
            .replacingOccurrences(of: "-", with: "−")
    }

    private var footer: [SidebarFact] {
        var facts: [SidebarFact] = []
        if !externalIPManager.ispName.isEmpty {
            let name = externalIPManager.ispName.replacingOccurrences(of: "^AS\\d+\\s+", with: "", options: .regularExpression)
            // Long company names would push the Wi-Fi facts off the row.
            let short = name.count > 28 ? name.prefix(27).trimmingCharacters(in: .whitespaces) + "…" : name
            let flag = externalIPManager.countryCode.isEmpty ? "" : "\(externalIPManager.flagEmoji) "
            facts.append(SidebarFact(label: "Provider", value: flag + short))
        }
        if wifi.isConnected && wifi.channel > 0 {
            facts.append(SidebarFact(label: "Channel", value: "\(wifi.channel)"))
        }
        if wifi.isConnected && !wifi.channelWidth.isEmpty {
            facts.append(SidebarFact(label: "Width", value: wifi.channelWidth))
        }
        return facts
    }
}

// MARK: - Disk

struct SidebarDiskPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    let height: CGFloat
    let extras: StorageExtrasMonitor

    var body: some View {
        let disk = systemMonitor.diskUsage
        let used = max(disk.total - disk.free, 0)
        let percent = disk.total > 0 ? used / disk.total * 100 : 0
        let largest = systemMonitor.topDiskProcesses.map(\.totalIO).max() ?? 1
        SidebarPane(height: height, footer: footer) {
            SidebarHeader(name: "Disk", value: String(format: "%.0f", percent), unit: "%",
                          status: StatColorScale.status(percent, preferences.thresholds.disk),
                          facts: [
                            SidebarFact(label: "Read", value: SidebarFormat.throughput(systemMonitor.diskReadRate * 1_000_000)),
                            SidebarFact(label: "Write", value: SidebarFormat.throughput(systemMonitor.diskWriteRate * 1_000_000))
                          ])
            SidebarChart(title: "Read solid, write dashed", data: systemMonitor.diskReadHistory,
                         second: systemMonitor.diskWriteHistory,
                         top: SidebarFormat.niceTop(max(systemMonitor.diskReadHistory.max() ?? 0,
                                                        systemMonitor.diskWriteHistory.max() ?? 0, 1)),
                         scale: { String(format: "%.0f MB/s", $0) })
            SidebarSegments(title: "Space, of \(SidebarFormat.gigabytes(disk.total))", parts: [
                part("Used", used, SidebarMetrics.level),
                part("Purgeable", min(disk.purgeable, disk.free), SidebarMetrics.neutral),
                part("Free", max(disk.free - disk.purgeable, 0), SidebarMetrics.track)
            ])
            SidebarUsers(title: "Using the most disk",
                         processes: systemMonitor.topDiskProcesses.prefix(5).map {
                             SidebarProcess(id: $0.pid, name: $0.name, fraction: $0.totalIO / max(largest, 0.001),
                                            value: SidebarFormat.throughput($0.totalIO))
                         },
                         empty: "No significant disk activity",
                         otherTitle: extras.drives.isEmpty && extras.externalVolumes.isEmpty ? nil : "All drives") { drives }
        }
        .onAppear { extras.start() }
        .onDisappear { extras.stop() }
    }

    private func part(_ name: String, _ amount: Double, _ color: Color) -> SidebarSegments.Part {
        SidebarSegments.Part(name: name, amount: amount, value: SidebarFormat.gigabytes(amount), color: color)
    }

    /// The drive in the worst shape, so a failing one shows without opening the list.
    private var worstDrive: NVMeDriveHealth? {
        extras.drives.min {
            ($0.hasCriticalWarning ? 0 : 1, $0.lifeRemainingPercent) < ($1.hasCriticalWarning ? 0 : 1, $1.lifeRemainingPercent)
        }
    }

    private func status(_ drive: NVMeDriveHealth) -> StatStatus {
        if drive.hasCriticalWarning || drive.lifeRemainingPercent <= 20 { return .critical }
        return drive.lifeRemainingPercent <= 50 ? .warning : .normal
    }

    private var footer: [SidebarFact] {
        var facts: [SidebarFact] = []
        if let drive = worstDrive {
            facts.append(SidebarFact(label: "Health", value: drive.hasCriticalWarning ? "Warning" : "\(drive.lifeRemainingPercent)%",
                                     status: status(drive)))
        }
        let temperature = systemMonitor.ssdTemperature > 0 ? systemMonitor.ssdTemperature : worstDrive?.temperatureC ?? 0
        if temperature > 0 {
            facts.append(SidebarFact(label: "Temperature", value: SidebarFormat.temperature(temperature, preferences)))
        }
        let backup = systemMonitor.timeMachineInfo
        facts.append(SidebarFact(label: "Time Machine", value: !backup.isConfigured ? "Not set up"
                                 : backup.isBackingUp ? "Backing up"
                                 : backup.lastBackupDate.map(SidebarFormat.ago) ?? "No backup yet"))
        return facts
    }

    @ViewBuilder
    private var drives: some View {
        ForEach(extras.externalVolumes) { volume in
            SidebarBarRow(name: volume.name, fraction: volume.usedFraction,
                          value: "\(SidebarFormat.bytes(volume.freeBytes)) free",
                          status: StatColorScale.status(volume.usedFraction * 100, preferences.thresholds.disk))
        }
        ForEach(extras.drives) { drive in
            VStack(alignment: .leading, spacing: 0) {
                SidebarValueRow(name: drive.name,
                                value: drive.hasCriticalWarning ? "Warning" : "\(drive.lifeRemainingPercent)% life left",
                                status: status(drive))
                Text(summary(drive))
                    .font(.system(size: SidebarMetrics.detailSize))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func summary(_ drive: NVMeDriveHealth) -> String {
        var parts = ["\(SidebarFormat.bytes(drive.dataWrittenBytes)) written"]
        if drive.powerOnHours > 0 {
            parts.append(drive.powerOnHours >= 48 ? "\(drive.powerOnHours / 24) days on" : "\(drive.powerOnHours)h on")
        }
        if drive.temperatureC > 0 { parts.append(SidebarFormat.temperature(drive.temperatureC, preferences)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Power

struct SidebarPowerPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    let height: CGFloat
    let extras: PerformanceExtrasMonitor
    let bluetooth: BluetoothBatteryMonitor

    private var power: PowerConsumptionInfo { systemMonitor.powerConsumptionInfo }
    private var isWall: Bool { systemMonitor.dcInPower > 0 }
    private var watts: Double { isWall ? systemMonitor.dcInPower : power.totalSystemPower }

    var body: some View {
        let profile = systemMonitor.thermalProfile
        SidebarPane(height: height, footer: footer) {
            SidebarHeader(name: isWall ? "Power, at the wall" : power.isEstimate ? "Power, estimated" : "Power",
                          value: String(format: "%.0f", watts), unit: "W",
                          status: watts >= profile.powerRed ? .critical : watts >= profile.powerOrange ? .warning : .normal,
                          facts: headerFacts)
            SidebarChart(data: systemMonitor.powerHistory,
                         top: SidebarFormat.niceTop((systemMonitor.powerHistory.max() ?? 0) * 1.1),
                         scale: { String(format: "%.0f W", $0) }, metric: .power,
                         // The history log keeps the power used inside the Mac, not at the wall.
                         hourTitle: isWall ? "Last hour, inside the Mac" : "Last hour")
            if power.cpuPower > 0 || power.gpuPower > 0 {
                SidebarSegments(title: "Where it goes", parts: [
                    part("CPU", power.cpuPower, SidebarMetrics.level),
                    part("GPU", power.gpuPower, SidebarMetrics.levelDeep),
                    part("Everything else", max(watts - power.cpuPower - power.gpuPower, 0), SidebarMetrics.neutral)
                ])
            }
            SidebarUsers(title: extras.energySupported ? "Using the most energy" : "Using the most energy, by CPU time",
                         processes: SidebarEnergy.processes(extras),
                         empty: "Looking at processes",
                         otherTitle: "Sensors and devices") { sensors }
        }
        .onAppear {
            extras.start()
            bluetooth.start()
        }
        .onDisappear {
            extras.stop()
            bluetooth.stop()
        }
    }

    private func part(_ name: String, _ amount: Double, _ color: Color) -> SidebarSegments.Part {
        SidebarSegments.Part(name: name, amount: amount, value: String(format: "%.0f W", amount), color: color)
    }

    private var temperatures: [SidebarFact] {
        [("CPU temp", systemMonitor.cpuTemperature), ("SSD temp", systemMonitor.ssdTemperature),
         ("GPU temp", systemMonitor.gpuTemperature), ("Memory temp", systemMonitor.memoryTemperature)]
            .filter { $0.1 > 0 }
            .map { SidebarFact(label: $0.0, value: SidebarFormat.temperature($0.1, preferences),
                               status: SidebarFormat.temperatureStatus($0.1, systemMonitor.thermalProfile)) }
    }

    private var headerFacts: [SidebarFact] { Array(temperatures.prefix(2)) }

    private var footer: [SidebarFact] {
        var facts: [SidebarFact] = []
        if let fans = SidebarFormat.fans(systemMonitor.fanInfo) { facts.append(SidebarFact(label: "Fans", value: fans)) }
        for device in bluetooth.peripherals.prefix(3) {
            let label = SidebarEnergy.shortName(device.name)
            guard !facts.contains(where: { $0.label == label }) else { continue }
            facts.append(SidebarFact(label: label, value: "\(device.batteryPercent)%", status: SidebarEnergy.batteryStatus(device.batteryPercent)))
        }
        // Nothing with a battery connected: the other temperatures fill the row.
        if facts.count < 2 { facts += temperatures.dropFirst(2) }
        return facts
    }

    @ViewBuilder
    private var sensors: some View {
        ForEach(temperatures) { fact in
            SidebarValueRow(name: fact.label.replacingOccurrences(of: "temp", with: "temperature"), value: fact.value, status: fact.status)
        }
        let fan = systemMonitor.fanInfo
        if !fan.isEstimate {
            ForEach(Array(fan.speeds.enumerated()), id: \.offset) { index, speed in
                SidebarValueRow(name: fan.speeds.count > 1 ? "Fan \(index + 1)" : "Fan",
                                value: "\(speed) rpm" + (index < fan.targetSpeeds.count ? ", target \(fan.targetSpeeds[index])" : ""))
            }
        }
        if power.adapterInfo.isConnected && power.adapterInfo.wattage > 0 {
            SidebarValueRow(name: "Power adapter", value: "\(power.adapterInfo.wattage) W")
        }
        ForEach(bluetooth.peripherals) { device in
            SidebarBarRow(name: device.name, fraction: Double(device.batteryPercent) / 100, value: "\(device.batteryPercent)%",
                          status: SidebarEnergy.batteryStatus(device.batteryPercent))
        }
    }
}

@MainActor
private enum SidebarEnergy {
    static func processes(_ extras: PerformanceExtrasMonitor) -> [SidebarProcess] {
        let largest = extras.topEnergyProcesses.map(\.milliwatts).max() ?? 1
        return extras.topEnergyProcesses.prefix(5).map {
            SidebarProcess(id: $0.pid, name: $0.name, fraction: $0.milliwatts / max(largest, 0.001),
                           value: $0.isEstimate ? String(format: "%.1f%%", $0.milliwatts)
                               : $0.milliwatts >= 1000 ? String(format: "%.2f W", $0.milliwatts / 1000)
                               : $0.milliwatts < 1 ? "<1 mW" : String(format: "%.0f mW", $0.milliwatts))
        }
    }

    static func batteryStatus(_ percent: Int) -> StatStatus {
        percent < 20 ? .critical : percent < 40 ? .warning : .normal
    }

    /// "Keyboard" from "Sam's Magic Keyboard with Touch ID"; other names stay as they are.
    static func shortName(_ name: String) -> String {
        ["Keyboard", "Trackpad", "Mouse", "AirPods", "Headphones", "Controller", "Pencil"]
            .first { name.localizedCaseInsensitiveContains($0) } ?? String(name.prefix(16))
    }
}

// MARK: - Battery

struct SidebarBatteryPane: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject private var preferences: PreferencesManager
    let height: CGFloat
    let extras: PerformanceExtrasMonitor

    static func status(_ battery: BatteryInfo) -> StatStatus {
        if battery.isPluggedIn || battery.isCharging { return .normal }
        return battery.chargeLevel < 20 ? .critical : battery.chargeLevel < 40 ? .warning : .normal
    }

    static func state(_ battery: BatteryInfo) -> String {
        battery.isCharging ? "Charging" : battery.isPluggedIn ? "Plugged in" : "On battery"
    }

    var body: some View {
        let battery = systemMonitor.batteryInfo
        SidebarPane(height: height, footer: footer) {
            SidebarHeader(name: "Battery", value: String(format: "%.0f", battery.chargeLevel), unit: "%",
                          status: Self.status(battery), facts: headerFacts)
            SidebarChart(data: [], top: 100, scale: { String(format: "%.0f%%", $0) }, metric: .battery, hourOnly: true)
            SidebarUsers(title: extras.energySupported ? "Using the most energy" : "Using the most energy, by CPU time",
                         processes: SidebarEnergy.processes(extras), empty: "Looking at processes")
            let adapter = systemMonitor.powerConsumptionInfo.adapterInfo
            if adapter.isConnected && adapter.wattage > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    SidebarCaption(title: "Power adapter")
                    SidebarValueRow(name: adapter.model.isEmpty || adapter.model == "Unknown" ? adapter.type : adapter.model,
                                    value: "\(adapter.wattage) W")
                }
            }
        }
        .onAppear { extras.start() }
        .onDisappear { extras.stop() }
    }

    private var headerFacts: [SidebarFact] {
        let battery = systemMonitor.batteryInfo
        var facts = [SidebarFact(label: "State", value: Self.state(battery))]
        if battery.timeRemaining != 0 {
            facts.append(SidebarFact(label: battery.isCharging ? "Time to full" : "Time left",
                                     value: battery.timeRemaining < 0 ? "Calculating" : SidebarFormat.minutes(battery.timeRemaining)))
        }
        return facts
    }

    private var footer: [SidebarFact] {
        let battery = systemMonitor.batteryInfo
        var facts: [SidebarFact] = []
        if battery.maxCapacity > 0 && battery.maxCapacity <= 100 {
            facts.append(SidebarFact(label: "Health", value: "\(battery.maxCapacity)%",
                                     status: battery.maxCapacity < 60 ? .critical : battery.maxCapacity < 80 ? .warning : .normal))
        }
        if battery.cycleCount > 0 { facts.append(SidebarFact(label: "Cycles", value: "\(battery.cycleCount)")) }
        if battery.temperature > 0 {
            facts.append(SidebarFact(label: "Temperature", value: SidebarFormat.temperature(battery.temperature, preferences)))
        }
        if battery.amperage != 0 && battery.voltage > 0 {
            facts.append(SidebarFact(label: battery.amperage > 0 ? "Charging at" : "Drawing",
                                     value: String(format: "%.1f W", abs(battery.amperage * battery.voltage) / 1_000_000)))
        }
        return facts
    }
}
