//
//  Mac_StatsApp.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI
import Combine
import ServiceManagement

@main
struct Mac_StatsApp: App {
    @State private var systemMonitor = SystemMonitor()
    @StateObject private var preferences = PreferencesManager()
    @StateObject private var imageManager = MenuBarImageManager()
    @StateObject private var wifiManager = WiFiManager()
    @State private var statsHistory = StatsHistoryLogger()

    init() {
        // Handle launch at startup registration
        setupLaunchAtStartup()
    }
    
    var body: some Scene {
        MenuBarExtra {
            // Simplified menu for quick access with environment access
            MenuBarDropdownView()
                .environment(systemMonitor)
                .environmentObject(preferences)
                .environmentObject(ExternalIPManager.shared)
                .environmentObject(wifiManager)
                .environment(statsHistory)
                .onAppear { systemMonitor.viewerDidAppear() }
                .onDisappear { systemMonitor.viewerDidDisappear() }
        } label: {
            // The view for the menu bar icon itself
            MenuBarLabelView(imageManager: imageManager, systemMonitor: systemMonitor, preferences: preferences, statsHistory: statsHistory)
        }
        .menuBarExtraStyle(.window)

        Window("History", id: "history") {
            HistoryView(statsHistory: statsHistory)
                .environmentObject(preferences)
        }
        .defaultPosition(.center)

        // A real Settings scene: standard preference tabs, Command-comma, and a
        // normal window level instead of floating above every other app.
        Settings {
            SettingsView(statsHistory: statsHistory)
                .environmentObject(preferences)
                .environment(systemMonitor)
                .environmentObject(ExternalIPManager.shared)
                .environmentObject(wifiManager)
                .onAppear { systemMonitor.viewerDidAppear() }
                .onDisappear { systemMonitor.viewerDidDisappear() }
        }
    }
    
    private func setupLaunchAtStartup() {
        if #available(macOS 13.0, *) {
            // Check if we should be registered for launch at startup
            if preferences.launchAtStartup {
                do {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } catch {
                    print("Failed to register for launch at startup: \(error)")
                }
            }
        }
    }
}

// New dropdown menu view for the menu bar extra
struct MenuBarDropdownView: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    @AppStorage("lastMenuTab") private var selectedTab: MonitorTab = .overview
    @Namespace private var tabHighlightNS
    @State private var performanceExtras = PerformanceExtrasMonitor()
    @State private var storageExtras = StorageExtrasMonitor()
    @State private var bluetoothBatteries = BluetoothBatteryMonitor()
    @State private var systemDetails = SystemDetailsMonitor()
    /// Natural height of the selected tab's content, measured inside the scroll view.
    @State private var contentHeight: CGFloat = 0

    /// The scroll area never grows past this, keeping the whole dropdown at most ~620pt tall.
    private static let maxScrollHeight: CGFloat = 520
    private static let minScrollHeight: CGFloat = 160
    /// Width of the section content; the sidebar style adds the rail beside it.
    private static let contentWidth: CGFloat = 350
    /// The live sidebar: wide enough for a section name and its reading on one line.
    private static let railWidth: CGFloat = 168

    enum MonitorTab: String, CaseIterable {
        case overview = "Overview"
        case cpu = "CPU"
        case memory = "Memory"
        case network = "Network"
        case disk = "Disk"
        case power = "Power"
        case battery = "Battery"
        case otherMacs = "Remote Macs"

        var icon: String {
            switch self {
            case .overview: return "square.grid.2x2.fill"
            case .cpu:      return "cpu.fill"
            case .memory:   return "memorychip.fill"
            case .network:  return "antenna.radiowaves.left.and.right"
            case .disk:     return "internaldrive.fill"
            case .power:    return "bolt.fill"
            case .battery:  return "battery.100"
            case .otherMacs: return "desktopcomputer"
            }
        }
    }

    private var visibleTabs: [MonitorTab] {
        MonitorTab.allCases.filter { tab in
            switch tab {
            case .battery:   return systemMonitor.batteryInfo.present
            case .otherMacs: return !peerBrowser.peers.isEmpty
            default:         return true
            }
        }
    }

    /// Other Macs sharing their readings; the section appears once one is found.
    private var peerBrowser: PeerStatsBrowser { PeerStatsService.shared.browser }

    /// The sidebar shows every reading itself, so it has no Overview section.
    private var railTabs: [MonitorTab] {
        visibleTabs.filter { $0 != .overview }
    }

    /// The section on screen. In the sidebar style a saved Overview (from the top
    /// tabs style) or a Battery tab on a Mac without one falls back to CPU.
    private var shownTab: MonitorTab {
        if preferences.dropdownNavigationStyle == .sidebar && !railTabs.contains(selectedTab) {
            return .cpu
        }
        return selectedTab
    }

    // MARK: - Body

    var body: some View {
        Group {
            switch preferences.dropdownNavigationStyle {
            case .topTabs: topTabsLayout
            case .sidebar: sidebarLayout
            }
        }
        .background(.thickMaterial)
        .onAppear {
            bluetoothBatteries.preferences = preferences
            peerBrowser.beginWatching()
        }
        .onDisappear {
            peerBrowser.endWatching()
        }
    }

    private var topTabsLayout: some View {
        VStack(spacing: 0) {
            tabBar
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.sm)

            Divider()

            tabContent

            Divider()

            footer
        }
        .frame(width: Self.contentWidth)
    }

    /// Labeled rail on the left; the content column keeps the top-tabs width so the
    /// section views lay out exactly the same in both styles.
    private var sidebarLayout: some View {
        HStack(spacing: 0) {
            sidebarRail

            Divider()

            // When the rail is taller than a short tab's content, the content sits at
            // the top and the dropdown keeps the rail's height instead of shrinking.
            tabContent
                .frame(maxHeight: .infinity, alignment: .top)
                .frame(width: Self.contentWidth)
        }
    }

    /// The selected tab's section view, scrolled once it outgrows the height cap.
    private var tabContent: some View {
        ScrollView(.vertical, showsIndicators: true) {
            Group {
                switch shownTab {
                case .overview:
                    OverviewSectionView(systemDetails: systemDetails) { tab in
                        guard visibleTabs.contains(tab) else { return }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    }
                    .environment(systemMonitor)
                case .cpu:
                    CPUSectionView(openWindow: openWindow, extras: performanceExtras)
                        .environment(systemMonitor)
                case .memory:
                    MemorySectionView(openWindow: openWindow)
                        .environment(systemMonitor)
                case .network:
                    NetworkSectionView(openWindow: openWindow)
                        .environment(systemMonitor)
                case .disk:
                    DiskSectionView(extras: storageExtras)
                        .environment(systemMonitor)
                case .power:
                    PowerSectionView(extras: performanceExtras, bluetooth: bluetoothBatteries)
                        .environment(systemMonitor)
                case .battery:
                    BatterySectionView()
                        .environment(systemMonitor)
                case .otherMacs:
                    OtherMacsSectionView(browser: peerBrowser)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: shownTab)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height.rounded(.up)
            } action: { height in
                contentHeight = height
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // ScrollView has no ideal height of its own (min/max frames here made every
        // tab collapse to the minimum), so give it the measured content height.
        .frame(height: scrollHeight)
    }

    // MARK: - Live sidebar

    /// The sidebar doubles as the overview: each section carries its current
    /// reading, so every number is one glance away while another section is open.
    /// History, Settings and Quit sit at the bottom.
    private var sidebarRail: some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                Text(systemMonitor.systemInfo.modelName.isEmpty || systemMonitor.systemInfo.modelName == "Unknown"
                     ? "Mac" : systemMonitor.systemInfo.modelName)
                    .font(.system(size: Theme.FontSize.headline, weight: .bold))
                    .lineLimit(1)
                Text("Up \(formatUptime(systemMonitor.systemInfo.uptime))")
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, Theme.Spacing.sm + 2)
            .padding(.bottom, Theme.Spacing.sm)

            GlassEffectContainer(spacing: 2) {
                VStack(spacing: 2) {
                    ForEach(railTabs, id: \.self) { tab in
                        liveRailButton(for: tab)
                    }
                }
            }

            Spacer(minLength: Theme.Spacing.md)

            if systemMonitor.timeMachineInfo.isConfigured {
                HStack(spacing: 4) {
                    Image(systemName: systemMonitor.timeMachineInfo.isBackingUp
                          ? "arrow.clockwise.circle.fill" : "clock.arrow.circlepath")
                        .foregroundStyle(systemMonitor.timeMachineInfo.isBackingUp ? Color.blue : Color.secondary)
                    Text(systemMonitor.timeMachineInfo.isBackingUp
                         ? "Backing up"
                         : "Backup \(tmShortString(systemMonitor.timeMachineInfo.lastBackupDate))")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                .padding(.horizontal, Theme.Spacing.sm + 2)
                .padding(.bottom, Theme.Spacing.sm)
                .help("Time Machine")
            }

            HStack(spacing: 2) {
                FooterIconButton(systemName: "chart.xyaxis.line", help: "Open History") {
                    openWindow(id: "history")
                    dismissMenu()
                }
                FooterIconButton(systemName: "gearshape", help: "Open Settings") {
                    showSettings()
                    dismissMenu()
                }
                FooterIconButton(systemName: "power", help: "Quit Mac Stats", hoverTint: .red) {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(2)
            .modifier(ControlCapsuleGlass())
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, Theme.Spacing.md)
        .padding(.horizontal, Theme.Spacing.sm)
        .frame(width: Self.railWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.035))
    }

    /// One section in the live sidebar: its name and reading on one line, then a
    /// level bar (CPU, memory, disk, battery) or a second reading (network, power).
    private func liveRailButton(for tab: MonitorTab) -> some View {
        let isSelected = shownTab == tab
        let reading = railReading(for: tab)
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                selectedTab = tab
            }
        } label: {
            VStack(alignment: .leading, spacing: reading.details.count > 1 ? 2 : 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(tab.rawValue)
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(reading.value)
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(railColor(reading.status) ?? Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let fraction = reading.fraction {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(railColor(reading.status) ?? Color.accentColor)
                                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                            }
                        }
                        .accessibilityHidden(true)
                } else {
                    ForEach(Array(reading.details.enumerated()), id: \.offset) { index, line in
                        // With no reading beside the name, the first line is the main reading.
                        let isMain = index == 0 && reading.value.isEmpty
                        Text(line)
                            .font(.system(size: isMain ? Theme.FontSize.body : Theme.FontSize.caption,
                                          weight: isMain ? .semibold : .regular))
                            .foregroundStyle(isMain ? Color.primary : Color.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.sm + 2)
            .padding(.vertical, Theme.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .modifier(SelectedTabGlass(isSelected: isSelected, namespace: tabHighlightNS))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tab.rawValue)
        .accessibilityLabel(tab.rawValue)
        .accessibilityValue(([reading.value] + reading.details).filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// What a sidebar section shows: its main reading beside the name, then a
    /// level bar or lines of smaller readings.
    private struct RailReading {
        var value: String
        var fraction: Double? = nil
        var details: [String] = []
        var status: StatStatus = .normal
    }

    /// Orange and red for readings past their warning and critical levels; nil
    /// leaves ordinary readings in the default colours.
    private func railColor(_ status: StatStatus) -> Color? {
        switch status {
        case .normal:   return nil
        case .warning:  return .orange
        case .critical: return .red
        }
    }

    private func railReading(for tab: MonitorTab) -> RailReading {
        let thresholds = preferences.thresholds
        switch tab {
        case .cpu:
            let usage = systemMonitor.cpuUsage
            return RailReading(value: String(format: "%.0f%%", usage), fraction: usage / 100,
                               status: StatColorScale.status(usage, thresholds.cpu))
        case .memory:
            let memory = systemMonitor.memoryUsage
            let percent = memory.total > 0 ? memory.used / memory.total * 100 : 0
            return RailReading(value: String(format: "%.0f%%", percent), fraction: percent / 100,
                               status: StatColorScale.status(percent, thresholds.memory))
        case .disk:
            let disk = systemMonitor.diskUsage
            let percent = disk.total > 0 ? (disk.total - disk.free) / disk.total * 100 : 0
            return RailReading(value: String(format: "%.0f%%", percent), fraction: percent / 100,
                               status: StatColorScale.status(percent, thresholds.disk))
        case .network:
            let unit: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
            let down = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: unit,
                                                           autoScale: preferences.autoScaleNetwork)
            let up = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: unit,
                                                         autoScale: preferences.autoScaleNetwork)
            // Too long for the name's line in bits per second, so both rates go below it.
            return RailReading(value: "", details: ["↓ \(down.value) \(down.unit)", "↑ \(up.value) \(up.unit)"])
        case .power:
            let watts = systemMonitor.dcInPower > 0
                ? systemMonitor.dcInPower : systemMonitor.powerConsumptionInfo.totalSystemPower
            var parts: [String] = []
            if systemMonitor.cpuTemperature > 0 {
                let temp = systemMonitor.cpuTemperature
                parts.append(preferences.temperatureUnit == .fahrenheit
                             ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(temp))
                             : String(format: "%.0f°C", temp))
            }
            let fan = systemMonitor.fanInfo
            if !fan.isEstimate && fan.rpm > 0 {
                parts.append(String(format: "fans %.0f rpm", fan.rpm))
            }
            return RailReading(value: String(format: "%.0f W", watts),
                               details: parts.isEmpty ? [] : [parts.joined(separator: " · ")])
        case .battery:
            let battery = systemMonitor.batteryInfo
            let level = battery.chargeLevel
            let status: StatStatus = battery.isPluggedIn ? .normal : level < 20 ? .critical : level < 40 ? .warning : .normal
            return RailReading(value: String(format: "%.0f%%", level), fraction: level / 100, status: status)
        case .otherMacs:
            let peers = peerBrowser.peers
            let lines = peers.prefix(3).map { peer -> String in
                guard let stats = peer.stats else { return peer.displayName }
                return peer.isResponding
                    ? "\(peer.displayName) · \(String(format: "%.0f%%", stats.cpu))"
                    : "\(peer.displayName) · not responding"
            }
            return RailReading(value: "\(peers.count)", details: Array(lines))
        case .overview:
            return RailReading(value: "")
        }
    }

    // MARK: - Tab bar

    /// Icon-only tabs with a single glass pill that expands to show the selected tab's name.
    /// The header behind it is flat material so glass never samples other glass.
    private var tabBar: some View {
        GlassEffectContainer(spacing: 2) {
            HStack(spacing: 2) {
                ForEach(visibleTabs, id: \.self) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: Theme.FontSize.headline, weight: .medium))
                                // Red dot when another tab's metric is in its "red" range, so a
                                // CPU spike is noticeable while you're looking at Network.
                                if hasAlert(tab) && !isSelected {
                                    Circle()
                                        .fill(Color.red)
                                        .frame(width: 6, height: 6)
                                        .offset(x: 4, y: -3)
                                }
                            }
                            if isSelected {
                                Text(tab.rawValue)
                                    .font(.system(size: Theme.FontSize.label, weight: .semibold))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                            }
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .padding(.horizontal, isSelected ? Theme.Spacing.md : 0)
                        .frame(maxWidth: isSelected ? nil : .infinity)
                        .frame(height: 30)
                        // Glass is applied to the label itself (not a background layer) so the
                        // icon and name render inside it; inside a GlassEffectContainer a separate
                        // tinted background pill is composited over the label and hides it.
                        .modifier(SelectedTabGlass(isSelected: isSelected, namespace: tabHighlightNS))
                        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(isSelected ? 1 : 0)
                    .help(tab.rawValue)
                    .accessibilityLabel(tab.rawValue)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Color.primary.opacity(0.08))
        )
    }

    // MARK: - Footer

    /// Battery / Time Machine status on the left, window and quit actions on the right.
    private var footer: some View {
        HStack(spacing: Theme.Spacing.md) {
            statusStrip

            Spacer(minLength: Theme.Spacing.sm)

            HStack(spacing: 2) {
                FooterIconButton(systemName: "chart.xyaxis.line", help: "Open History") {
                    openWindow(id: "history")
                    dismissMenu()
                }
                FooterIconButton(systemName: "gearshape", help: "Open Settings") {
                    showSettings()
                    dismissMenu()
                }
                FooterIconButton(systemName: "power", help: "Quit Mac Stats", hoverTint: .red) {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(2)
            // The actions are controls, so they float on one glass capsule, like a toolbar group.
            // Cards stay flat material (see Theme.swift); this sits on the flat window background.
            .modifier(ControlCapsuleGlass())
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
    }

    @ViewBuilder
    private var statusStrip: some View {
        HStack(spacing: Theme.Spacing.md) {
            if systemMonitor.batteryInfo.present {
                let pct = systemMonitor.batteryInfo.chargeLevel
                HStack(spacing: 4) {
                    Image(systemName: systemMonitor.batteryInfo.isCharging ? "bolt.fill" : "battery.100")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(pct < 20 ? .red : pct < 40 ? .orange : .green)
                    Text("\(Int(pct))%")
                        .font(.system(size: Theme.FontSize.caption, weight: .medium, design: .monospaced))
                        .foregroundStyle(pct < 20 ? Color.red : pct < 40 ? Color.orange : Color.primary.opacity(0.7))
                }
            }

            if systemMonitor.timeMachineInfo.isConfigured {
                HStack(spacing: 4) {
                    Image(systemName: systemMonitor.timeMachineInfo.isBackingUp
                          ? "arrow.clockwise.circle.fill" : "clock.arrow.circlepath")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(systemMonitor.timeMachineInfo.isBackingUp ? Color.blue : Color.secondary)
                    Text(systemMonitor.timeMachineInfo.isBackingUp
                         ? "Backing up"
                         : tmShortString(systemMonitor.timeMachineInfo.lastBackupDate))
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.7))
                }
            }
        }
    }

    // MARK: - Helpers

    /// Content height clamped to the allowed range; the full height until the first measurement.
    private var scrollHeight: CGFloat {
        guard contentHeight > 0 else { return Self.maxScrollHeight }
        return min(max(contentHeight, Self.minScrollHeight), Self.maxScrollHeight)
    }

    private func formatUptime(_ uptime: TimeInterval) -> String {
        let t = Int(uptime)
        let d = t / 86400; let h = (t % 86400) / 3600; let m = (t % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        return "\(m)m"
    }

    private func tmShortString(_ date: Date?) -> String {
        guard let date else { return "Never" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Mac Stats has no Dock icon, so it has to be made active or the Settings
    /// window opens behind whatever app is in front.
    private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }

    private func dismissMenu() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NSApp.sendAction(Selector(("dismiss:")), to: nil, from: nil)
        }
    }

    // Uses the same critical thresholds as StatColorScale, so the tab-bar alert dot
    // agrees with whatever color that same metric is drawn in once you open it.
    private func hasAlert(_ tab: MonitorTab) -> Bool {
        switch tab {
        case .cpu:
            return systemMonitor.cpuUsage >= preferences.thresholds.cpu.critical
        case .memory:
            guard systemMonitor.memoryUsage.total > 0 else { return false }
            let pct = (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
            return pct >= preferences.thresholds.memory.critical
        case .disk:
            guard systemMonitor.diskUsage.total > 0 else { return false }
            let pct = ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100
            return pct >= preferences.thresholds.disk.critical
        case .battery:
            return systemMonitor.batteryInfo.present
                && !systemMonitor.batteryInfo.isCharging
                && systemMonitor.batteryInfo.chargeLevel < 20
        case .overview, .network, .power, .otherMacs:
            return false
        }
    }
}

/// Gives the selected tab an accent-tinted glass pill that morphs between tabs.
private struct SelectedTabGlass: ViewModifier {
    let isSelected: Bool
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if isSelected && snapshotsDrawFlat {
            content.background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(Color.accentColor.opacity(0.22)))
        } else if isSelected {
            content
                .glassEffect(.regular.tint(Color.accentColor.opacity(0.3)).interactive(),
                             in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                .glassEffectID("selectedTabPill", in: namespace)
        } else {
            content
        }
    }
}

/// The capsule of window and quit buttons: glass, like a toolbar group.
private struct ControlCapsuleGlass: ViewModifier {
    func body(content: Content) -> some View {
        if snapshotsDrawFlat {
            content.background(Capsule().fill(Color.primary.opacity(0.08)))
        } else {
            content.glassEffect(.regular, in: Capsule())
        }
    }
}

/// Glass draws as an opaque white sheet off screen, hiding what it sits on, so
/// debug snapshot runs (`--snapshots`) draw flat fills in its place.
@MainActor private var snapshotsDrawFlat: Bool {
    #if DEBUG
    return DebugSnapshots.isActive
    #else
    return false
    #endif
}

/// Small icon button for the dropdown footer with a hover highlight.
private struct FooterIconButton: View {
    let systemName: String
    let help: String
    var hoverTint: Color = .primary
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: Theme.FontSize.body, weight: .medium))
                .foregroundStyle(isHovering ? hoverTint : Color.secondary)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(hoverTint.opacity(isHovering ? 0.12 : 0))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

// CPU Section
struct CPUSectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    let openWindow: OpenWindowAction
    let extras: PerformanceExtrasMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main CPU Usage Card
            VStack(spacing: 0) {
                // Big reading on the left, load and thermal state on the right.
                HStack(alignment: .bottom, spacing: Theme.Spacing.md) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(format: "%.0f%%", systemMonitor.cpuUsage))
                            .font(.system(size: 34, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(cpuColor(systemMonitor.cpuUsage))
                            .contentTransition(.numericText(value: systemMonitor.cpuUsage))
                            .animation(.easeInOut(duration: 0.3), value: systemMonitor.cpuUsage)
                        if !systemMonitor.cpuCoreUsages.isEmpty {
                            Text("\(systemMonitor.cpuCoreUsages.count) cores")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: 4) {
                        if systemMonitor.cpuLoadAverages.one > 0 {
                            HStack(spacing: 4) {
                                Text("Load")
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f · %.2f · %.2f",
                                            systemMonitor.cpuLoadAverages.one,
                                            systemMonitor.cpuLoadAverages.five,
                                            systemMonitor.cpuLoadAverages.fifteen))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                            }
                            .help("Load average over 1, 5 and 15 minutes")
                        }
                        HStack(spacing: 4) {
                            Image(systemName: "thermometer.medium")
                                .foregroundStyle(temperatureColor(systemMonitor.cpuTemperature))
                            Text(formatTemp(systemMonitor.cpuTemperature))
                                .monospacedDigit()
                                .foregroundStyle(temperatureColor(systemMonitor.cpuTemperature))
                            Text("·")
                                .foregroundStyle(.secondary)
                            Circle()
                                .fill(thermalPressureColor(systemMonitor.fanInfo.thermalPressure))
                                .frame(width: 6, height: 6)
                            Text(systemMonitor.fanInfo.thermalPressure)
                                .foregroundStyle(.primary)
                        }
                        .help("CPU temperature and thermal pressure")
                    }
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .lineLimit(1)
                }
                .padding(Theme.Spacing.lg)

                // Usage History Chart
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Usage History")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary.opacity(0.7))
                            Text(formatUptime(systemMonitor.systemInfo.uptime))
                                .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                .foregroundStyle(.secondary.opacity(0.7))
                        }
                        .help("Last restart: \(formatBootTime(systemMonitor.systemInfo.bootTime))")
                    }

                    if !systemMonitor.cpuHistory.isEmpty {
                        ExpandableHistoryChart(metric: .cpu, color: .blue) {
                            CPUSparklineView(data: systemMonitor.cpuHistory)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: Theme.Radius.control)
                            .fill(Color.blue.opacity(0.1))
                            .frame(height: 50)
                            .overlay(
                                Text("Loading...")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                            )
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)

                // Per-core CPU breakdown
                if !systemMonitor.cpuCoreUsages.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Per-Core Usage")
                                .font(.system(size: Theme.FontSize.label, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if systemMonitor.pCoreCount > 0 {
                                HStack(spacing: 8) {
                                    HStack(spacing: 3) {
                                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                                        Text("P-cores").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary)
                                    }
                                    HStack(spacing: 3) {
                                        Circle().fill(Color.blue).frame(width: 6, height: 6)
                                        Text("E-cores").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        CoreUsageGridView(
                            coreUsages: systemMonitor.cpuCoreUsages,
                            pCoreCount: systemMonitor.pCoreCount
                        )
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.bottom, Theme.Spacing.lg)
                }

                // Cluster frequency (Apple Silicon only)
                if extras.frequencySupported, let freq = extras.clusterFrequency {
                    Divider().opacity(0.3).padding(.horizontal, Theme.Spacing.lg)
                    HStack(spacing: 0) {
                        Text("Frequency")
                            .font(.system(size: Theme.FontSize.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        VStack(spacing: 2) {
                            Text(formatGHz(freq.pCoreMHz))
                                .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.orange)
                            Text("P-cores")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 64)
                        VStack(spacing: 2) {
                            Text(formatGHz(freq.eCoreMHz))
                                .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.blue)
                            Text("E-cores")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 64)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)
                }

                // Fans
                if !systemMonitor.fanInfo.isEstimate,
                   systemMonitor.fanInfo.rpm > 0 || !systemMonitor.fanInfo.speeds.isEmpty {
                    Divider().opacity(0.3).padding(.horizontal, Theme.Spacing.lg)
                    HStack(spacing: 0) {
                        HStack(spacing: 5) {
                            Image(systemName: "fanblades.fill")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                            Text("Fans")
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(fanSpeedText(systemMonitor.fanInfo))
                            .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)

            // GPU card
            if let gpu = extras.gpuUtilization {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Image(systemName: "square.stack.3d.up.fill")
                            .font(.system(size: Theme.FontSize.headline))
                            .foregroundStyle(Color.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GPU")
                                .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            if systemMonitor.gpuTemperature > 0 {
                                Text(formatTemp(systemMonitor.gpuTemperature))
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: Theme.Radius.small)
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: 70, height: 6)
                            RoundedRectangle(cornerRadius: Theme.Radius.small)
                                .fill(gpuColor(gpu))
                                .frame(width: 70 * CGFloat(min(gpu / 100, 1)), height: 6)
                        }
                        Text(String(format: "%.0f%%", gpu))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(gpuColor(gpu))
                            .frame(minWidth: 44, alignment: .trailing)
                    }

                    if extras.gpuHistory.count >= 2 {
                        MetricChart(data: extras.gpuHistory, color: .indigo, fixedDomain: 0...100) { _ in "100%" }
                            .frame(height: 40)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Top Processes Section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.blue)
                    Text("Top Processes")
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.lg)
                
                Divider()
                    .padding(.horizontal, Theme.Spacing.lg)
                
                if systemMonitor.topProcesses.isEmpty {
                    Text("Loading processes...")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.lg)
                } else {
                    ForEach(Array(systemMonitor.topProcesses.prefix(5).enumerated()), id: \.element.id) { index, process in
                        ProcessRowView(process: process, rank: index + 1)
                            .processActions(pid: process.pid, name: process.name)
                    }
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.lg)
        }
        .onAppear { extras.start() }
        .onDisappear { extras.stop() }
    }

    private func formatTemp(_ celsius: Double) -> String {
        preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    private func formatGHz(_ mhz: Double) -> String {
        mhz >= 1000
            ? String(format: "%.2f GHz", mhz / 1000)
            : String(format: "%.0f MHz", mhz)
    }

    private func fanSpeedText(_ fan: FanInfo) -> String {
        if fan.speeds.count > 2 {
            let avg = fan.speeds.reduce(0, +) / fan.speeds.count
            return "\(fan.speeds.count) fans · \(avg) RPM avg"
        }
        if !fan.speeds.isEmpty {
            return fan.speeds.map { "\($0)" }.joined(separator: " · ") + " RPM"
        }
        return String(format: "%.0f RPM", fan.rpm)
    }

    private func thermalPressureColor(_ pressure: String) -> Color {
        let lower = pressure.lowercased()
        if lower.contains("nominal") || lower.contains("normal") { return .green }
        if lower.contains("moderate") || lower.contains("fair") { return .yellow }
        if lower.contains("heavy") || lower.contains("serious") { return .orange }
        return .red
    }

    private func gpuColor(_ usage: Double) -> Color {
        switch usage {
        case 0..<30: return .green
        case 30..<60: return .blue
        case 60..<80: return .orange
        default: return .red
        }
    }

    private func cpuColor(_ usage: Double) -> Color {
        StatColorScale.cpu(usage)
    }

    private func formatUptime(_ uptime: TimeInterval) -> String {
        let t = Int(uptime)
        let d = t / 86400; let h = (t % 86400) / 3600; let m = (t % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        return "\(m)m"
    }

    private func cpuStatus(_ usage: Double) -> String {
        switch usage {
        case 0..<30: return "Low Usage"
        case 30..<60: return "Normal"
        case 60..<80: return "High Usage"
        default: return "Very High"
        }
    }
    
    private func temperatureColor(_ temp: Double) -> Color {
        systemMonitor.thermalProfile.temperatureColor(temp)
    }
}

// Process Row View - Polished design
struct ProcessRowView: View {
    let process: SystemProcessInfo
    let rank: Int
    
    // Cache computed colors
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .blue
        }
    }
    
    private var usageColor: Color {
        switch process.cpuUsage {
        case 0..<30: return .green
        case 30..<60: return .blue
        case 60..<80: return .orange
        default: return .red
        }
    }
    
    private var usageWidth: CGFloat {
        CGFloat(min(process.cpuUsage / 100, 1.0))
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank badge
            ZStack {
                Circle()
                    .fill(rankColor.opacity(0.15))
                    .frame(width: 24, height: 24)
                Text("\(rank)")
                    .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                    .foregroundStyle(rankColor)
            }
            
            // Process info
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                
                HStack(spacing: 4) {
                    Image(systemName: "cpu")
                        .font(.system(size: Theme.FontSize.caption))
                    Text(String(format: "%.1f%%", process.cpuUsage))
                        .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                }
                .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            // Usage bar - simplified without GeometryReader
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 50, height: 6)
                
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(usageColor)
                    .frame(width: 50 * usageWidth, height: 6)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color(NSColor.controlBackgroundColor).opacity(rank <= 3 ? 0.15 : 0))
        )
        .padding(.horizontal, Theme.Spacing.xs)
        .drawingGroup() // Flatten view hierarchy for better performance
    }
}

// Memory Section - Polished design matching CPU section
struct MemorySectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    let openWindow: OpenWindowAction
    
    private var memoryPercent: Double {
        guard systemMonitor.memoryUsage.total > 0 else { return 0 }
        return (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
    }
    
    private var memoryFree: Double {
        systemMonitor.memoryUsage.total - systemMonitor.memoryUsage.used
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main Memory Usage Card
            VStack(spacing: 0) {
                // Memory Usage Display
                HStack(alignment: .top, spacing: 16) {
                    // Large percentage with circular progress
                    ZStack {
                        // Background circle
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 90, height: 90)
                        
                        // Progress circle
                        Circle()
                            .trim(from: 0, to: memoryPercent / 100)
                            .stroke(
                                memoryColor(memoryPercent),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.5), value: memoryPercent)
                        
                        // Percentage text
                        VStack(spacing: 2) {
                            Text(String(format: "%.0f", memoryPercent))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(memoryColor(memoryPercent))
                            Text("%")
                                .font(.system(size: Theme.FontSize.body, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    // Memory stats
                    VStack(alignment: .leading, spacing: 12) {
                        // Used memory badge
                        HStack(spacing: 6) {
                            Image(systemName: "chart.pie.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Used")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f GB", systemMonitor.memoryUsage.used))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.purple)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                        
                        // Free memory badge
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Free")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f GB", memoryFree))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.green)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                    }
                    
                    Spacer()
                }
                .padding(Theme.Spacing.lg)
                
                // Memory breakdown
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Memory Breakdown")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Total: \(String(format: "%.2f GB", systemMonitor.memoryUsage.total))")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    
                    // Memory bar
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            // Background
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color.gray.opacity(0.2))
                            
                            // Used memory
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.purple, Color.purple.opacity(0.7)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geometry.size.width * CGFloat(memoryPercent / 100))
                            
                            // Percentage overlay
                            HStack {
                                if memoryPercent > 15 {
                                    Text(String(format: "%.1f%%", memoryPercent))
                                        .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.leading, Theme.Spacing.sm)
                                }
                                Spacer()
                            }
                        }
                    }
                    .frame(height: 24)
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)

            // Composition / Pressure / Swap / Process counts
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Memory Composition")
                        .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(memoryPressureLabel)
                        .font(.system(size: Theme.FontSize.caption, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(memoryPressureColor)
                        )
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    compositionRow(label: "App", value: systemMonitor.memoryComposition.app, color: .purple)
                    compositionRow(label: "Wired", value: systemMonitor.memoryComposition.wired, color: .red)
                    compositionRow(label: "Compressed", value: systemMonitor.memoryComposition.compressed, color: .orange)
                    compositionRow(label: "Cached", value: systemMonitor.memoryComposition.cached, color: .blue)
                    compositionRow(label: "Free", value: systemMonitor.memoryComposition.free, color: .green)
                    if systemMonitor.swapUsage.total > 0 {
                        compositionRow(label: "Swap",
                                       value: systemMonitor.swapUsage.used,
                                       color: systemMonitor.swapUsage.used > 0.1 ? .orange : .secondary)
                    }
                }

                if systemMonitor.processCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "square.grid.3x3.fill")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Text("\(systemMonitor.processCount) processes · \(systemMonitor.threadCount) threads")
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)

            // Memory History Chart
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Usage History")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Last \(systemMonitor.memoryHistory.count) samples")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    if !systemMonitor.memoryHistory.isEmpty {
                        ExpandableHistoryChart(metric: .memory, color: .purple) {
                            MemorySparklineView(data: systemMonitor.memoryHistory)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: Theme.Radius.control)
                            .fill(Color.purple.opacity(0.1))
                            .frame(height: 50)
                            .overlay(Text("Loading...").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary))
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.lg)
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)

            // Top Memory Processes Section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.purple)
                    Text("Top Memory Processes")
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.lg)
                
                Divider()
                    .padding(.horizontal, Theme.Spacing.lg)
                
                if systemMonitor.topMemoryProcesses.isEmpty {
                    Text("Loading processes...")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.lg)
                } else {
                    ForEach(Array(systemMonitor.topMemoryProcesses.prefix(5).enumerated()), id: \.element.id) { index, process in
                        MemoryProcessRowView(process: process, rank: index + 1, totalMemory: systemMonitor.memoryUsage.total)
                            .processActions(pid: process.pid, name: process.name)
                    }
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.lg)
        }
    }
    
    private func memoryColor(_ usage: Double) -> Color {
        StatColorScale.memory(usage)
    }

    private var memoryPressureLabel: String {
        switch systemMonitor.memoryPressure {
        case .normal: return "Normal"
        case .warning: return "Warning"
        case .critical: return "Critical"
        }
    }

    private var memoryPressureColor: Color {
        switch systemMonitor.memoryPressure {
        case .normal: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    @ViewBuilder
    private func compositionRow(label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: Theme.FontSize.caption))
                .foregroundStyle(.secondary)
            Spacer()
            Text(String(format: "%.2f GB", value))
                .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
        }
    }
}

// Memory Process Row View
struct MemoryProcessRowView: View {
    let process: SystemProcessInfo
    let rank: Int
    let totalMemory: Double
    
    private var memoryMB: Double {
        (totalMemory * 1024 * process.memoryUsage / 100)
    }
    
    private var memoryText: String {
        if memoryMB >= 1000 {
            return String(format: "%.2f GB", memoryMB / 1024)
        } else {
            return String(format: "%.0f MB", memoryMB)
        }
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .purple
        }
    }
    
    private var usageColor: Color {
        switch process.memoryUsage {
        case 0..<3: return .green
        case 3..<6: return .blue
        case 6..<8: return .orange
        default: return .red
        }
    }
    
    private var usageWidth: CGFloat {
        CGFloat(min(process.memoryUsage / 10, 1.0))
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank badge
            ZStack {
                Circle()
                    .fill(rankColor.opacity(0.15))
                    .frame(width: 24, height: 24)
                Text("\(rank)")
                    .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                    .foregroundStyle(rankColor)
            }
            
            // Process info
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                
                HStack(spacing: 4) {
                    Image(systemName: "memorychip")
                        .font(.system(size: Theme.FontSize.caption))
                    Text(memoryText)
                        .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                }
                .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            // Usage bar - simplified without GeometryReader
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 50, height: 6)
                
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(usageColor)
                    .frame(width: 50 * usageWidth, height: 6)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color(NSColor.controlBackgroundColor).opacity(rank <= 3 ? 0.15 : 0))
        )
        .padding(.horizontal, Theme.Spacing.xs)
        .drawingGroup() // Flatten view hierarchy for better performance
    }
}

// Network Section - Polished design matching CPU and Memory sections
struct NetworkSectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var externalIPManager: ExternalIPManager
    @EnvironmentObject var wifiManager: WiFiManager
    @StateObject private var wifiSwitcher = WiFiNetworkSwitcher()
    let openWindow: OpenWindowAction

    /// Snapshot runs open the network list so it appears in the render.
    private var expandsWiFiPicker: Bool {
        #if DEBUG
        return DebugSnapshots.isActive
        #else
        return false
        #endif
    }

    /// The Wi-Fi card reads from WiFiManager; refresh it once a join settles.
    private func connectWiFiSwitcher() {
        wifiSwitcher.onConnectionChanged = { [weak wifiManager] in
            wifiManager?.refreshWiFiInfo()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                wifiManager?.refreshWiFiInfo()
            }
        }
    }
    
    private var downloadMbps: Double {
        (systemMonitor.networkUsage.download * 8) / 1_000_000 // Convert bytes/s to Mbps
    }
    
    private var uploadMbps: Double {
        (systemMonitor.networkUsage.upload * 8) / 1_000_000 // Convert bytes/s to Mbps
    }
    
    private var totalMbps: Double {
        downloadMbps + uploadMbps
    }
    
    // Dynamically scale the gauge based on observed peak traffic
    private var dynamicScaleMbps: Double {
        let downloadPeak = systemMonitor.downloadHistory.map { ($0 * 8) / 1_000_000 }.max() ?? 0
        let uploadPeak = systemMonitor.uploadHistory.map { ($0 * 8) / 1_000_000 }.max() ?? 0
        let peak = max(totalMbps, downloadPeak + uploadPeak)
        let niceScales: [Double] = [1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 10000]
        return niceScales.first(where: { $0 >= peak * 1.25 }) ?? 10000
    }
    
    private var speedUnit: String {
        totalMbps >= 1000 ? "Gbps" : "Mbps"
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // External IP and ISP Card
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    // Globe icon with flag emoji
                    ZStack {
                        Circle()
                            .fill(Color.blue.opacity(0.1))
                            .frame(width: 50, height: 50)
                        
                        if !externalIPManager.countryCode.isEmpty {
                            Text(externalIPManager.flagEmoji)
                                .font(.system(size: 28))
                        } else {
                            Image(systemName: "globe")
                                .font(.system(size: 24))
                                .foregroundStyle(Color.blue)
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        // Local IP
                        if !systemMonitor.localIPAddress.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "wifi")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                                Text("Local IP")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            CopyableValue(value: systemMonitor.localIPAddress, name: "Local IP") {
                                Text(systemMonitor.localIPAddress)
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                            }
                            Divider()
                                .padding(.vertical, 2)
                        }

                        // External IP
                        HStack(spacing: 6) {
                            Image(systemName: "network")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                            Text("External IP")
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        
                        if externalIPManager.isLoading {
                            Text("Loading...")
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                        } else if !externalIPManager.externalIP.isEmpty {
                            CopyableValue(value: externalIPManager.externalIP, name: "External IP") {
                                Text(externalIPManager.externalIP)
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.primary)
                            }
                        } else {
                            Text("Not Available")
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        
                        // ISP Name
                        if !externalIPManager.ispName.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "building.2")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                                Text(cleanISPName(externalIPManager.ispName))
                                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                                    .foregroundStyle(.blue)
                                    .lineLimit(1)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // Refresh button
                    Button(action: {
                        externalIPManager.refreshExternalIP()
                    }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: Theme.FontSize.headline))
                            .foregroundStyle(externalIPManager.isLoading ? Color.secondary : Color.blue)
                    }
                    .buttonStyle(.plain)
                    .disabled(externalIPManager.isLoading)
                    .rotationEffect(.degrees(externalIPManager.isLoading ? 360 : 0))
                    .animation(externalIPManager.isLoading ? Animation.linear(duration: 1).repeatForever(autoreverses: false) : .default, value: externalIPManager.isLoading)
                }
                .padding(Theme.Spacing.lg)
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)
            
            // WiFi Card
            if wifiManager.wifiInfo.isConnected && !wifiManager.wifiInfo.networkName.isEmpty {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.1))
                                .frame(width: 40, height: 40)
                            Image(systemName: wifiSignalIcon(wifiManager.wifiInfo.linkQuality))
                                .font(.system(size: 18))
                                .foregroundStyle(Color.green)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(wifiManager.wifiInfo.networkName)
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                Text(String(format: "%.0f%%", wifiManager.wifiInfo.linkQuality * 100))
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.green)

                                if wifiManager.wifiInfo.channel > 0 {
                                    Text("Ch \(wifiManager.wifiInfo.channel)")
                                        .font(.system(size: Theme.FontSize.caption))
                                        .foregroundStyle(.secondary)
                                }

                                if !wifiManager.wifiInfo.band.isEmpty {
                                    Text(wifiManager.wifiInfo.band)
                                        .font(.system(size: Theme.FontSize.caption))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .lineLimit(1)

                            // Link speed sits on the second line: the first can't fit it at 11pt.
                            if !wifiManager.wifiInfo.wifiStandard.isEmpty || !wifiManager.wifiInfo.channelWidth.isEmpty
                                || wifiManager.wifiInfo.linkSpeedMbps > 0 {
                                HStack(spacing: 8) {
                                    if !wifiManager.wifiInfo.wifiStandard.isEmpty {
                                        Text(wifiManager.wifiInfo.wifiStandard)
                                            .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                            .foregroundStyle(.blue)
                                    }

                                    if !wifiManager.wifiInfo.channelWidth.isEmpty {
                                        Text(wifiManager.wifiInfo.channelWidth)
                                            .font(.system(size: Theme.FontSize.caption))
                                            .foregroundStyle(.secondary)
                                    }

                                    if wifiManager.wifiInfo.linkSpeedMbps > 0 {
                                        // Proportional font: monospaced didn't fit beside Wi-Fi 6E + 160 MHz.
                                        Text(wifiManager.formattedLinkSpeed())
                                            .font(.system(size: Theme.FontSize.caption))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                            .fixedSize()
                                    }
                                }
                                .lineLimit(1)
                            }
                        }

                        Spacer()

                        // Signal quality bar
                        VStack(spacing: 2) {
                            signalStrengthBars(quality: wifiManager.wifiInfo.linkQuality)
                            Text("\(wifiManager.wifiInfo.signalStrength) dBm")
                                .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .padding(Theme.Spacing.md)

                    WiFiNetworkPicker(switcher: wifiSwitcher, startsExpanded: expandsWiFiPicker)
                        .onAppear { connectWiFiSwitcher() }
                }
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            } else if wifiManager.wifiInfo.isWiFiEnabled {
                // Wi-Fi is on but not joined to anything: still offer the picker.
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.gray.opacity(0.12))
                                .frame(width: 40, height: 40)
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 18))
                                .foregroundStyle(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Wi-Fi")
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold))
                            Text("Not connected")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(Theme.Spacing.md)

                    WiFiNetworkPicker(switcher: wifiSwitcher, startsExpanded: expandsWiFiPicker)
                        .onAppear { connectWiFiSwitcher() }
                }
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Main Network Usage Card
            VStack(spacing: 0) {
                // Network Usage Display
                HStack(alignment: .top, spacing: 16) {
                    // Total speed indicator
                    ZStack {
                        // Background circle
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 90, height: 90)
                        
                        // Progress circle (based on a 100 Mbps scale)
                        Circle()
                            .trim(from: 0, to: min(totalMbps / dynamicScaleMbps, 1.0))
                            .stroke(
                                Color.green,
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.5), value: totalMbps)
                        
                        // Speed text
                        VStack(spacing: 2) {
                            Text(formatSpeed(totalMbps))
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(.green)
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                            Text(speedUnit)
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, Theme.Spacing.sm)
                    }
                    
                    // Download and Upload stats
                    VStack(alignment: .leading, spacing: 12) {
                        // Download badge
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Download")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(formatSpeedWithUnit(downloadMbps))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.blue)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                        
                        // Upload badge
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Upload")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(formatSpeedWithUnit(uploadMbps))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.orange)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                    }
                    
                    Spacer()
                }
                .padding(Theme.Spacing.lg)
                
                // Network History Charts
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Network Activity")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Last \(systemMonitor.downloadHistory.count) samples")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    
                    // Download history
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 6, height: 6)
                            Text("Download")
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        
                        if !systemMonitor.downloadHistory.isEmpty {
                            NetworkSparklineView(data: systemMonitor.downloadHistory, color: .blue)
                                .frame(height: 35)
                        } else {
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color.blue.opacity(0.1))
                                .frame(height: 35)
                        }
                    }
                    
                    // Upload history
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 6, height: 6)
                            Text("Upload")
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        
                        if !systemMonitor.uploadHistory.isEmpty {
                            NetworkSparklineView(data: systemMonitor.uploadHistory, color: .orange)
                                .frame(height: 35)
                        } else {
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color.orange.opacity(0.1))
                                .frame(height: 35)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            
            // Session totals card
            if systemMonitor.sessionBytesDownloaded > 0 || systemMonitor.sessionBytesUploaded > 0 {
                HStack(spacing: 0) {
                    Spacer()
                    VStack(spacing: 2) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: Theme.FontSize.headline))
                            .foregroundStyle(Color.blue)
                        Text("Downloaded")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Text(formatSessionBytes(systemMonitor.sessionBytesDownloaded))
                            .font(.system(size: Theme.FontSize.body, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.blue)
                    }
                    Spacer()
                    Divider().frame(height: 36)
                    Spacer()
                    VStack(spacing: 2) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: Theme.FontSize.headline))
                            .foregroundStyle(Color.orange)
                        Text("Uploaded")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Text(formatSessionBytes(systemMonitor.sessionBytesUploaded))
                            .font(.system(size: Theme.FontSize.body, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                }
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Top Network Processes Section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.green)
                    Text("Top Network Processes")
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.lg)
                
                Divider()
                    .padding(.horizontal, Theme.Spacing.lg)
                
                if systemMonitor.topNetworkProcesses.isEmpty {
                    Text("Loading processes...")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.lg)
                } else {
                    ForEach(Array(systemMonitor.topNetworkProcesses.prefix(5).enumerated()), id: \.element.id) { index, process in
                        NetworkProcessRowView(process: process, rank: index + 1)
                            .processActions(pid: process.pid, name: process.name)
                    }
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.lg)
        }
        .onAppear { systemMonitor.networkProcessesViewerDidAppear() }
        .onDisappear { systemMonitor.networkProcessesViewerDidDisappear() }
    }

    private func formatSpeed(_ mbps: Double) -> String {
        if mbps >= 1000 {
            return String(format: "%.1f", mbps / 1000)
        } else if mbps >= 10 {
            return String(format: "%.1f", mbps)
        } else {
            return String(format: "%.2f", mbps)
        }
    }

    private func formatSpeedWithUnit(_ mbps: Double) -> String {
        mbps >= 1000
            ? String(format: "%.2f Gbps", mbps / 1000)
            : "\(formatSpeed(mbps)) Mbps"
    }
    
    private func cleanISPName(_ ispName: String) -> String {
        if let asRange = ispName.range(of: "^AS\\d+\\s+", options: .regularExpression) {
            return String(ispName[asRange.upperBound...])
        }
        return ispName
    }

    private func wifiSignalIcon(_ quality: Double) -> String {
        switch quality {
        case 0.75...: return "wifi"
        case 0.5..<0.75: return "wifi"
        case 0.25..<0.5: return "wifi.exclamationmark"
        default: return "wifi.slash"
        }
    }

    @ViewBuilder
    private func signalStrengthBars(quality: Double) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(Double(i + 1) <= quality * 4 ? Color.green : Color.gray.opacity(0.3))
                    .frame(width: 4, height: CGFloat(4 + i * 3))
            }
        }
    }

    private func formatSessionBytes(_ bytes: Double) -> String {
        if bytes >= 1_073_741_824 {
            return String(format: "%.2f GB", bytes / 1_073_741_824)
        } else if bytes >= 1_048_576 {
            return String(format: "%.1f MB", bytes / 1_048_576)
        } else if bytes >= 1024 {
            return String(format: "%.0f KB", bytes / 1024)
        } else {
            return "< 1 KB"
        }
    }
}

// Disk Section
struct DiskSectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    let extras: StorageExtrasMonitor

    private var usedDisk: Double {
        systemMonitor.diskUsage.total - systemMonitor.diskUsage.free
    }
    
    private var purelyFree: Double {
        max(systemMonitor.diskUsage.free - systemMonitor.diskUsage.purgeable, 0)
    }
    
    private var diskPercent: Double {
        guard systemMonitor.diskUsage.total > 0 else { return 0 }
        return (usedDisk / systemMonitor.diskUsage.total) * 100
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main Disk Usage Card
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    // Circular progress gauge
                    ZStack {
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 90, height: 90)
                        
                        Circle()
                            .trim(from: 0, to: diskPercent / 100)
                            .stroke(
                                diskColor(diskPercent),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.5), value: diskPercent)
                        
                        VStack(spacing: 2) {
                            Text(String(format: "%.0f", diskPercent))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(diskColor(diskPercent))
                            Text("%")
                                .font(.system(size: Theme.FontSize.body, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    // Storage stats
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            Image(systemName: "internaldrive.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.mint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Used")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(formatGB(usedDisk))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.mint)
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                        
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(Color.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Free")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(formatGB(purelyFree))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.green)
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                    }
                    
                    Spacer()
                }
                .padding(Theme.Spacing.lg)
                
                // Storage breakdown bar
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Storage Breakdown")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("Total: \(formatGB(systemMonitor.diskUsage.total))")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color.gray.opacity(0.2))
                            
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.mint, Color.mint.opacity(0.7)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geometry.size.width * CGFloat(diskPercent / 100))
                            
                            HStack {
                                if diskPercent > 15 {
                                    Text(String(format: "%.1f%%", diskPercent))
                                        .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.leading, Theme.Spacing.sm)
                                }
                                Spacer()
                            }
                        }
                    }
                    .frame(height: 24)
                    
                    // Space legend
                    HStack(spacing: 16) {
                        HStack(spacing: 4) {
                            Circle().fill(Color.mint).frame(width: 6, height: 6)
                            Text("Used \(formatGB(usedDisk))")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                        if systemMonitor.diskUsage.purgeable > 1 {
                            HStack(spacing: 4) {
                                Circle().fill(Color.yellow.opacity(0.8)).frame(width: 6, height: 6)
                                Text("Purgeable \(formatGB(systemMonitor.diskUsage.purgeable))")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        HStack(spacing: 4) {
                            Circle().fill(Color.gray.opacity(0.3)).frame(width: 6, height: 6)
                            Text("Free \(formatGB(purelyFree))")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)
            
            // Disk I/O Rate badges
            if systemMonitor.diskReadRate > 0 || systemMonitor.diskWriteRate > 0 {
                HStack(spacing: 10) {
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(.mint)
                            .font(.system(size: Theme.FontSize.label))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Read").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary)
                            Text(String(format: "%.1f MB/s", systemMonitor.diskReadRate))
                                .font(.system(size: Theme.FontSize.body, weight: .semibold, design: .rounded))
                                .foregroundStyle(.mint)
                        }
                    }
                    .padding(Theme.Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Color(NSColor.controlBackgroundColor).opacity(0.5)))
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundStyle(.orange)
                            .font(.system(size: Theme.FontSize.label))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Write").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary)
                            Text(String(format: "%.1f MB/s", systemMonitor.diskWriteRate))
                                .font(.system(size: Theme.FontSize.body, weight: .semibold, design: .rounded))
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(Theme.Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Color(NSColor.controlBackgroundColor).opacity(0.5)))
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Disk I/O History
            if !systemMonitor.diskReadHistory.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("I/O History")
                        .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle().fill(Color.mint).frame(width: 6, height: 6)
                            Text("Read").font(.system(size: Theme.FontSize.caption, weight: .medium)).foregroundStyle(.secondary)
                        }
                        GenericSparklineView(data: systemMonitor.diskReadHistory, color: .mint)
                            .frame(height: 30)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Circle().fill(Color.orange).frame(width: 6, height: 6)
                            Text("Write").font(.system(size: Theme.FontSize.caption, weight: .medium)).foregroundStyle(.secondary)
                        }
                        GenericSparklineView(data: systemMonitor.diskWriteHistory, color: .orange)
                            .frame(height: 30)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Top Disk Processes Section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.mint)
                    Text("Top Disk Processes")
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.lg)
                
                Divider()
                    .padding(.horizontal, Theme.Spacing.lg)
                
                if systemMonitor.topDiskProcesses.isEmpty {
                    Text("No significant disk activity")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.lg)
                } else {
                    ForEach(Array(systemMonitor.topDiskProcesses.prefix(5).enumerated()), id: \.element.id) { index, process in
                        DiskProcessRowView(process: process, rank: index + 1)
                            .processActions(pid: process.pid, name: process.name)
                    }
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)
            .padding(.bottom, Theme.Spacing.lg)

            // Time Machine Card
            if systemMonitor.timeMachineInfo.isConfigured {
                HStack(spacing: 12) {
                    Image(systemName: systemMonitor.timeMachineInfo.isBackingUp
                          ? "arrow.clockwise.circle.fill"
                          : "clock.arrow.circlepath")
                        .font(.system(size: 22))
                        .foregroundStyle(
                            systemMonitor.timeMachineInfo.isBackingUp
                                ? Color.blue
                                : Color.mint
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Time Machine")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        if systemMonitor.timeMachineInfo.isBackingUp {
                            Text("Backing up…")
                                .font(.system(size: Theme.FontSize.label))
                                .foregroundStyle(.blue)
                        } else if let date = systemMonitor.timeMachineInfo.lastBackupDate {
                            Text("Last backup: \(relativeBackupString(date))")
                                .font(.system(size: Theme.FontSize.label))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("No backups yet")
                                .font(.system(size: Theme.FontSize.label))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }

            // External / removable drives
            if !extras.externalVolumes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "externaldrive.fill")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.purple)
                        Text("External Drives")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        Spacer()
                    }

                    ForEach(extras.externalVolumes) { volume in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: volume.isRemovable || volume.isEjectable
                                      ? "externaldrive.fill" : "internaldrive.fill")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                                Text(volume.name)
                                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(formatVolumeBytes(volume.freeBytes)) free")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                            }
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: Theme.Radius.small)
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(height: 5)
                                GeometryReader { geo in
                                    RoundedRectangle(cornerRadius: Theme.Radius.small)
                                        .fill(Color.purple)
                                        .frame(width: geo.size.width * CGFloat(volume.usedFraction), height: 5)
                                }
                                .frame(height: 5)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }

            // SSD Health card (NVMe SMART)
            if !extras.drives.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.mint)
                        Text("SSD Health")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        Spacer()
                    }

                    ForEach(extras.drives) { drive in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(drive.name)
                                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(drive.hasCriticalWarning ? Color.red : Color.green)
                                        .frame(width: 6, height: 6)
                                    Text(drive.hasCriticalWarning ? "Warning" : "Healthy")
                                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                        .foregroundStyle(drive.hasCriticalWarning ? .red : .green)
                                }
                            }

                            HStack {
                                Text("Life Remaining")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(drive.lifeRemainingPercent)%")
                                    .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(ssdLifeColor(drive.lifeRemainingPercent))
                            }
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: Theme.Radius.small)
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(height: 6)
                                GeometryReader { geo in
                                    RoundedRectangle(cornerRadius: Theme.Radius.small)
                                        .fill(ssdLifeColor(drive.lifeRemainingPercent))
                                        .frame(width: geo.size.width * CGFloat(drive.lifeRemainingPercent) / 100, height: 6)
                                }
                                .frame(height: 6)
                            }

                            Text(ssdSummaryLine(drive))
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.lg)
            }
        }
        .onAppear { extras.start() }
        .onDisappear { extras.stop() }
    }

    private func formatVolumeBytes(_ bytes: Double) -> String {
        let tb = bytes / 1_000_000_000_000.0
        if tb >= 1 { return String(format: "%.1f TB", tb) }
        return String(format: "%.0f GB", bytes / 1_000_000_000.0)
    }

    private func ssdLifeColor(_ percent: Int) -> Color {
        if percent > 50 { return .green }
        if percent > 20 { return .yellow }
        return .red
    }

    private func ssdSummaryLine(_ drive: NVMeDriveHealth) -> String {
        var parts: [String] = []
        let tb = drive.dataWrittenBytes / 1_000_000_000_000.0
        parts.append(tb >= 1
                     ? String(format: "%.1f TB written", tb)
                     : String(format: "%.0f GB written", drive.dataWrittenBytes / 1_000_000_000.0))
        if drive.powerOnHours > 0 {
            parts.append(drive.powerOnHours >= 48
                         ? String(format: "%.0f days on", Double(drive.powerOnHours) / 24.0)
                         : "\(drive.powerOnHours)h on")
        }
        if drive.temperatureC > 0 {
            parts.append(String(format: "%.0f°C", drive.temperatureC))
        }
        return parts.joined(separator: " · ")
    }

    private func relativeBackupString(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func diskColor(_ percent: Double) -> Color {
        StatColorScale.disk(percent)
    }

    private func formatGB(_ gb: Double) -> String {
        if gb >= 1000 {
            return String(format: "%.1f TB", gb / 1000)
        } else {
            return String(format: "%.0f GB", gb)
        }
    }
}

// Disk Process Row View
struct DiskProcessRowView: View {
    let process: ProcessDiskInfo
    let rank: Int
    
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .mint
        }
    }
    
    private var usageWidth: CGFloat {
        // Scale bar relative to 10 MB/s max
        CGFloat(min(process.totalIO / (10 * 1_048_576), 1.0))
    }
    
    private func formatRate(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_048_576 {
            return String(format: "%.1fM", bytesPerSec / 1_048_576)
        } else if bytesPerSec >= 1024 {
            return String(format: "%.0fK", bytesPerSec / 1024)
        } else {
            return "0K"
        }
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank badge
            ZStack {
                Circle()
                    .fill(rankColor.opacity(0.15))
                    .frame(width: 24, height: 24)
                Text("\(rank)")
                    .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                    .foregroundStyle(rankColor)
            }
            
            // Process info
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: Theme.FontSize.caption))
                        Text(formatRate(process.bytesRead))
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                    }
                    .foregroundStyle(.blue)
                    
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: Theme.FontSize.caption))
                        Text(formatRate(process.bytesWritten))
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                    }
                    .foregroundStyle(.orange)
                }
            }
            
            Spacer()
            
            // Usage bar
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 50, height: 6)
                
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.mint)
                    .frame(width: 50 * usageWidth, height: 6)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color(NSColor.controlBackgroundColor).opacity(rank <= 3 ? 0.15 : 0))
        )
        .padding(.horizontal, Theme.Spacing.xs)
        .drawingGroup()
    }
}

// Network Process Row View
struct NetworkProcessRowView: View {
    let process: ProcessNetworkInfo
    let rank: Int
    
    private var downloadMbps: Double {
        (process.bytesIn * 8) / 1_000_000
    }
    
    private var uploadMbps: Double {
        (process.bytesOut * 8) / 1_000_000
    }
    
    private var totalMbps: Double {
        downloadMbps + uploadMbps
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return .orange
        default: return .green
        }
    }
    
    private var usageWidth: CGFloat {
        CGFloat(min(totalMbps / 10, 1.0))
    }
    
    private func formatSpeed(_ mbps: Double) -> String {
        if mbps >= 1 {
            return String(format: "%.1fM", mbps)
        } else if mbps >= 0.001 {
            return String(format: "%.0fK", mbps * 1000)
        } else {
            return "0K"
        }
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank badge
            ZStack {
                Circle()
                    .fill(rankColor.opacity(0.15))
                    .frame(width: 24, height: 24)
                Text("\(rank)")
                    .font(.system(size: Theme.FontSize.caption, weight: .bold, design: .rounded))
                    .foregroundStyle(rankColor)
            }
            
            // Process info
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.system(size: Theme.FontSize.label, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: Theme.FontSize.caption))
                        Text(formatSpeed(downloadMbps))
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                    }
                    .foregroundStyle(.blue)
                    
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: Theme.FontSize.caption))
                        Text(formatSpeed(uploadMbps))
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                    }
                    .foregroundStyle(.orange)
                }
            }
            
            Spacer()
            
            // Usage bar - simplified without GeometryReader
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 50, height: 6)
                
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .fill(Color.green)
                    .frame(width: 50 * usageWidth, height: 6)
            }
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color(NSColor.controlBackgroundColor).opacity(rank <= 3 ? 0.15 : 0))
        )
        .padding(.horizontal, Theme.Spacing.xs)
        .drawingGroup() // Flatten view hierarchy for better performance
    }
}

// MARK: - Per-Core CPU Usage Grid
struct CoreUsageGridView: View {
    let coreUsages: [Double]
    let pCoreCount: Int
    private let barH: CGFloat = 22

    private func coreColor(_ i: Int) -> Color {
        guard pCoreCount > 0 else { return .orange }
        return i < pCoreCount ? .orange : .blue
    }

    var body: some View {
        let perRow = min(coreUsages.count, 12)
        let rowCount = max(1, (coreUsages.count + perRow - 1) / perRow)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<rowCount, id: \.self) { row in
                HStack(spacing: 4) {
                    let start = row * perRow
                    let end = min(start + perRow, coreUsages.count)
                    ForEach(start..<end, id: \.self) { i in
                        VStack(spacing: 2) {
                            Text(String(format: "%.0f", coreUsages[i]))
                                .font(.system(size: Theme.FontSize.caption, weight: .medium, design: .monospaced))
                                .foregroundStyle(coreColor(i))
                                .lineLimit(1)
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(coreColor(i).opacity(0.15))
                                    .frame(height: barH)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(coreColor(i))
                                    .frame(height: max(1, barH * CGFloat(coreUsages[i] / 100)))
                            }
                            .frame(height: barH)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

// MARK: - Dropdown charts (thin wrappers over MetricChart)

// Network throughput; input is bytes/s, shown in Mbps with an auto-scaled axis.
struct NetworkSparklineView: View {
    let data: [Double]
    let color: Color

    var body: some View {
        MetricChart(data: data.map { ($0 * 8) / 1_000_000 }, color: color, minTop: 0.1) { top in
            top >= 10 ? String(format: "%.0f Mbps", top) : String(format: "%.1f Mbps", top)
        }
        .accessibilityLabel("Network throughput history")
    }
}

// CPU usage, fixed 0-100% scale.
struct CPUSparklineView: View {
    let data: [Double]

    var body: some View {
        MetricChart(data: data, color: .blue, fixedDomain: 0...100) { String(format: "%.0f%%", $0) }
            .accessibilityLabel("CPU usage history")
    }
}

// Total system power, scaled to the thermal profile's red line (or the data peak if higher).
struct PowerSparklineView: View {
    let data: [Double]
    let maxWatts: Double

    var body: some View {
        let top = max(maxWatts, data.max() ?? 1)
        MetricChart(data: data, color: .orange, fixedDomain: 0...top) { top in
            String(format: "%.0f W", top)
        }
        .accessibilityLabel("Power history")
    }
}

// Memory usage, fixed 0-100% scale.
struct MemorySparklineView: View {
    let data: [Double]

    var body: some View {
        MetricChart(data: data, color: .purple, fixedDomain: 0...100) { String(format: "%.0f%%", $0) }
            .accessibilityLabel("Memory usage history")
    }
}

// Disk throughput in MB/s with an auto-scaled axis.
struct GenericSparklineView: View {
    let data: [Double]
    let color: Color

    var body: some View {
        MetricChart(data: data, color: color, minTop: 0.1) { top in
            top >= 10 ? String(format: "%.0f MB/s", top) : String(format: "%.1f MB/s", top)
        }
        .accessibilityLabel("Disk throughput history")
    }
}

// Power Section
struct PowerSectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    let extras: PerformanceExtrasMonitor
    let bluetooth: BluetoothBatteryMonitor

    private var watts: Double { systemMonitor.powerConsumptionInfo.totalSystemPower }
    private var cpuWatts: Double { systemMonitor.powerConsumptionInfo.cpuPower }
    private var gpuWatts: Double { systemMonitor.powerConsumptionInfo.gpuPower }
    private var isEstimate: Bool { systemMonitor.powerConsumptionInfo.isEstimate }
    private var temp: Double { systemMonitor.cpuTemperature }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main power card
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    // Watts gauge — ring scaled to 100 W
                    ZStack {
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 90, height: 90)
                        Circle()
                            .trim(from: 0, to: min(watts / systemMonitor.thermalProfile.powerRed, 1))
                            .stroke(powerColor(watts),
                                    style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.5), value: watts)
                        VStack(spacing: 1) {
                            Text(watts >= 100
                                 ? String(format: "%.0f", watts)
                                 : String(format: "%.1f", watts))
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(powerColor(watts))
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                            Text("W")
                                .font(.system(size: Theme.FontSize.label, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }

                    // CPU / GPU breakdown badges
                    VStack(alignment: .leading, spacing: 8) {
                        if cpuWatts > 0 {
                            powerBadge(label: "CPU", value: cpuWatts, icon: "cpu.fill", color: .orange)
                        }
                        if gpuWatts > 0 {
                            powerBadge(label: "GPU", value: gpuWatts, icon: "display", color: .blue)
                        }
                        if cpuWatts == 0 && gpuWatts == 0 {
                            powerBadge(label: "System", value: watts, icon: "power", color: .yellow)
                        }
                    }

                    Spacer()
                }
                .padding(Theme.Spacing.lg)

                // Temperatures row
                HStack(spacing: 10) {
                    powerTempBadge(label: "CPU", temp: temp, icon: "thermometer.medium")
                    if systemMonitor.gpuTemperature > 0 {
                        powerTempBadge(label: "GPU", temp: systemMonitor.gpuTemperature, icon: "display")
                    }
                    if systemMonitor.memoryTemperature > 0 {
                        powerTempBadge(label: "RAM", temp: systemMonitor.memoryTemperature, icon: "memorychip")
                    }
                    if systemMonitor.ssdTemperature > 0 {
                        powerTempBadge(label: "SSD", temp: systemMonitor.ssdTemperature, icon: "internaldrive")
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.sm)

                // Fan row
                HStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "fan.fill")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.blue)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("Fan")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                            let rpm = systemMonitor.fanInfo.speeds.first.map { Double($0) }
                                        ?? systemMonitor.fanInfo.rpm
                            Text(String(format: "%.0f RPM", rpm))
                                .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.blue)
                            if let target = systemMonitor.fanInfo.targetSpeeds.first {
                                Text(String(format: "→ %d tgt", target))
                                    .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, systemMonitor.dcInPower > 0 ? 8 : 16)

                // DC-in power row (if available)
                if systemMonitor.dcInPower > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "powerplug.fill")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(Color.green)
                        Text("Wall Power")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.0f W", systemMonitor.dcInPower))
                            .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.green)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.bottom, Theme.Spacing.lg)
                }
            }
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)

            // Power History Chart
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Power History")
                        .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Last \(systemMonitor.powerHistory.count) samples")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary.opacity(0.7))
                }
                if !systemMonitor.powerHistory.isEmpty {
                    ExpandableHistoryChart(metric: .power, color: .orange) {
                        PowerSparklineView(data: systemMonitor.powerHistory,
                                           maxWatts: systemMonitor.thermalProfile.powerRed)
                    }
                } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.control)
                        .fill(Color.yellow.opacity(0.1))
                        .frame(height: 50)
                        .overlay(Text("Loading...").font(.system(size: Theme.FontSize.caption)).foregroundStyle(.secondary))
                }
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.lg)
            .background(CardBackground())
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)

            // Battery card (shown when a battery is present, i.e. on laptops)
            if systemMonitor.batteryInfo.present {
                let battery = systemMonitor.batteryInfo
                let hasExtraStats = battery.cycleCount > 0
                    || (battery.maxCapacity > 0 && battery.maxCapacity <= 100)
                    || battery.temperature > 0
                    || (battery.amperage != 0 && battery.voltage > 0)
                VStack(spacing: 0) {
                    HStack {
                        Image(systemName: batteryIcon(battery.chargeLevel,
                                                       charging: battery.isCharging))
                            .font(.system(size: Theme.FontSize.headline))
                            .foregroundStyle(batteryColor(battery.chargeLevel))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Battery")
                                .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            Text(battery.isCharging
                                 ? "Charging"
                                 : (battery.isPluggedIn ? "Plugged In" : "On Battery"))
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%.0f%%", battery.chargeLevel))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(batteryColor(battery.chargeLevel))
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)

                    ProgressView(value: battery.chargeLevel, total: 100)
                        .tint(batteryColor(battery.chargeLevel))
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.bottom, (battery.timeRemaining > 0 || hasExtraStats) ? 8 : 16)

                    if battery.timeRemaining != 0 {
                        HStack {
                            Text(battery.isCharging ? "Time to Full" : "Time Remaining")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(battery.timeRemaining < 0
                                 ? "Calculating…"
                                 : formatMinutes(battery.timeRemaining))
                                .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.bottom, hasExtraStats ? 8 : 14)
                    }

                    if hasExtraStats {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            if battery.cycleCount > 0 {
                                batteryStat(label: "Cycles", value: "\(battery.cycleCount)",
                                            icon: "arrow.triangle.2.circlepath", color: .blue)
                            }
                            if battery.maxCapacity > 0 && battery.maxCapacity <= 100 {
                                batteryStat(label: "Health", value: "\(battery.maxCapacity)%",
                                            icon: "heart.fill", color: healthColor(battery.maxCapacity))
                            }
                            if battery.temperature > 0 {
                                batteryStat(label: "Temp", value: formatTemp(battery.temperature),
                                            icon: "thermometer.medium",
                                            color: tempColor(battery.temperature))
                            }
                            if battery.amperage != 0 && battery.voltage > 0 {
                                let watts = abs(battery.amperage / 1000.0 * battery.voltage / 1000.0)
                                let charging = battery.amperage > 0
                                batteryStat(label: charging ? "Charge Rate" : "Discharge",
                                            value: String(format: "%.1f W", watts),
                                            icon: charging ? "bolt.fill" : "minus.plus.batteryblock",
                                            color: charging ? .green : .orange)
                            }
                        }
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.bottom, Theme.Spacing.md)
                    }
                }
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Adapter card
            let adapter = systemMonitor.powerConsumptionInfo.adapterInfo
            if adapter.isConnected && adapter.wattage > 0 {
                HStack(spacing: 12) {
                    Image(systemName: "powerplug.fill")
                        .font(.system(size: Theme.FontSize.headline))
                        .foregroundStyle(Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Power Adapter")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        let label = adapter.model.isEmpty || adapter.model == "Unknown"
                            ? "\(adapter.wattage)W \(adapter.type)"
                            : adapter.model
                        Text(label)
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("\(adapter.wattage)W")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Energy impact card — top processes by billed energy
            if !extras.topEnergyProcesses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "bolt.circle.fill")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.yellow)
                        Text("Energy Impact")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        Spacer()
                        if !extras.energySupported {
                            Text("by CPU time")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                    }

                    if extras.energySupported && extras.energyHistory.count >= 2 {
                        MetricChart(data: extras.energyHistory, color: .orange, minTop: 100) { top in
                            String(format: "%.0f mW", top)
                        }
                        .frame(height: 40)
                    }

                    ForEach(extras.topEnergyProcesses) { process in
                        HStack {
                            Text(process.name)
                                .font(.system(size: Theme.FontSize.label))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(process.isEstimate
                                 ? String(format: "%.1f%%", process.milliwatts)
                                 : formatEnergy(process.milliwatts))
                                .font(.system(size: Theme.FontSize.caption, weight: .medium, design: .monospaced))
                                .foregroundStyle(.orange)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Bluetooth peripheral batteries
            if !bluetooth.peripherals.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.blue)
                        Text("Peripherals")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        Spacer()
                    }

                    ForEach(bluetooth.peripherals) { device in
                        HStack(spacing: 8) {
                            Image(systemName: device.iconName)
                                .font(.system(size: Theme.FontSize.label))
                                .foregroundStyle(.secondary)
                                .frame(width: 16)
                            Text(device.name)
                                .font(.system(size: Theme.FontSize.label))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: Theme.Radius.small)
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(width: 50, height: 6)
                                RoundedRectangle(cornerRadius: Theme.Radius.small)
                                    .fill(peripheralBatteryColor(device.batteryPercent))
                                    .frame(width: 50 * CGFloat(device.batteryPercent) / 100, height: 6)
                            }
                            Text("\(device.batteryPercent)%")
                                .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                                .foregroundStyle(peripheralBatteryColor(device.batteryPercent))
                                .frame(minWidth: 32, alignment: .trailing)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(CardBackground())
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            Spacer().frame(height: 16)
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

    private func peripheralBatteryColor(_ percent: Int) -> Color {
        switch percent {
        case 0..<20: return .red
        case 20..<40: return .orange
        default: return .green
        }
    }

    private func formatEnergy(_ milliwatts: Double) -> String {
        milliwatts >= 1000
            ? String(format: "%.2f W", milliwatts / 1000)
            : String(format: "%.0f mW", milliwatts)
    }

    @ViewBuilder
    private func powerTempBadge(label: String, temp: Double, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: Theme.FontSize.caption))
                .foregroundStyle(tempColor(temp))
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(.secondary)
                Text(formatTemp(temp))
                    .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tempColor(temp))
            }
        }
    }

    @ViewBuilder
    private func powerBadge(label: String, value: Double, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: Theme.FontSize.body))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(String(format: "%.0f W", value))
                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
            }
        }
        .padding(Theme.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control)
            .fill(Color(NSColor.controlBackgroundColor).opacity(0.5)))
    }

    private func formatTemp(_ celsius: Double) -> String {
        preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    private func powerColor(_ w: Double) -> Color {
        systemMonitor.thermalProfile.powerColor(w)
    }

    private func tempColor(_ c: Double) -> Color {
        systemMonitor.thermalProfile.temperatureColor(c)
    }

    private func batteryIcon(_ pct: Double, charging: Bool) -> String {
        if charging { return pct >= 99 ? "battery.100.bolt" : "battery.100.bolt" }
        switch pct {
        case 0..<12.5:  return "battery.0"
        case 12.5..<37.5: return "battery.25"
        case 37.5..<62.5: return "battery.50"
        case 62.5..<87.5: return "battery.75"
        default:         return "battery.100"
        }
    }

    private func batteryColor(_ pct: Double) -> Color {
        switch pct {
        case 0..<20: return .red
        case 20..<40: return .orange
        default: return .green
        }
    }

    private func healthColor(_ pct: Int) -> Color {
        switch pct {
        case 80...: return .green
        case 60..<80: return .yellow
        default: return .orange
        }
    }

    @ViewBuilder
    private func batteryStat(label: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: Theme.FontSize.label))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
        )
    }

    private func formatMinutes(_ minutes: Double) -> String {
        let m = Int(minutes)
        if m <= 0 { return "--" }
        return m < 60 ? "\(m)m" : "\(m / 60)h \(m % 60)m"
    }
}

// Overview Section - at-a-glance dashboard across all subsystems
struct OverviewSectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    let systemDetails: SystemDetailsMonitor
    /// Jumps the dropdown to a tile's detail tab.
    var onSelectTab: (MenuBarDropdownView.MonitorTab) -> Void = { _ in }

    private var memPercent: Double {
        guard systemMonitor.memoryUsage.total > 0 else { return 0 }
        return (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
    }

    private var diskPercent: Double {
        guard systemMonitor.diskUsage.total > 0 else { return 0 }
        return ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100
    }

    private var totalWatts: Double {
        systemMonitor.dcInPower > 0 ? systemMonitor.dcInPower : systemMonitor.powerConsumptionInfo.totalSystemPower
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // System identity card
            HStack(spacing: 12) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.blue)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(systemMonitor.systemInfo.modelName.isEmpty ? "Mac" : systemMonitor.systemInfo.modelName)
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        .lineLimit(1)
                    Text(systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    // Short form of the OS version, without the build number.
                    Text(shortOSVersion)
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 3) {
                        Image(systemName: "clock")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Text(formatUptime(systemMonitor.systemInfo.uptime))
                            .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Text("Since \(formatBootTime(systemMonitor.systemInfo.bootTime))")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.tertiary)
                }
                .help("Last restart: \(formatBootTime(systemMonitor.systemInfo.bootTime))")
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
            .background(cardBackground)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)

            // Metrics grid — 3 columns, tiles and order chosen in Settings
            let tiles = visibleTiles
            if !tiles.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(tiles) { tile in
                        overviewTile(tile)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Time Machine card (if configured)
            if preferences.showOverviewTimeMachine && systemMonitor.timeMachineInfo.isConfigured {
                HStack(spacing: 12) {
                    Image(systemName: systemMonitor.timeMachineInfo.isBackingUp
                          ? "arrow.clockwise.circle.fill" : "clock.arrow.circlepath")
                        .font(.system(size: 20))
                        .foregroundStyle(systemMonitor.timeMachineInfo.isBackingUp
                            ? Color.blue : Color.mint)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Time Machine")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        if systemMonitor.timeMachineInfo.isBackingUp {
                            Text("Backing up…")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.blue)
                        } else if let date = systemMonitor.timeMachineInfo.lastBackupDate {
                            Text("Last backup: \(relativeString(date))")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("No backups yet")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(cardBackground)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Top processes summary
            if preferences.showOverviewTopProcesses && !systemMonitor.topProcesses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Top Processes")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if systemMonitor.processCount > 0 {
                            Text("\(systemMonitor.processCount) total")
                                .font(.system(size: Theme.FontSize.caption))
                                .foregroundStyle(.secondary.opacity(0.7))
                        }
                    }
                    ForEach(Array(systemMonitor.topProcesses.prefix(3).enumerated()), id: \.element.id) { index, process in
                        ProcessRowView(process: process, rank: index + 1)
                            .processActions(pid: process.pid, name: process.name)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(cardBackground)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // System details — hostname, serial, build, displays
            if preferences.showOverviewSystem {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: Theme.FontSize.label))
                            .foregroundStyle(.secondary)
                        Text("System")
                            .font(.system(size: Theme.FontSize.body, weight: .semibold))
                        Spacer()
                    }

                    // Click any of these to copy it.
                    systemDetailRow("Hostname", systemDetails.hostname)
                    systemDetailRow("Serial", systemDetails.serialNumber)
                    systemDetailRow("Build", systemDetails.buildNumber)

                    if !systemDetails.displays.isEmpty {
                        Divider().opacity(0.3)
                        ForEach(systemDetails.displays) { display in
                            HStack {
                                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                                Text(display.name)
                                    .font(.system(size: Theme.FontSize.caption))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(display.widthPx)×\(display.heightPx) @ \(Int(display.refreshRateHz.rounded()))Hz")
                                    .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(cardBackground)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            Spacer().frame(height: 16)
        }
        .onAppear { systemDetails.start() }
        .onDisappear { systemDetails.stop() }
    }

    /// Enabled tiles in the user's order. The Battery tile stands in for CPU Temp
    /// on Macs without a battery, unless CPU Temp already has its own tile.
    private var visibleTiles: [OverviewTileID] {
        let enabled = preferences.overviewEnabledTiles
        return preferences.overviewTileOrder.filter { tile in
            guard enabled.contains(tile) else { return false }
            if tile == .battery && !systemMonitor.batteryInfo.present {
                return !enabled.contains(.cpuTemp)
            }
            if tile == .fan {
                return !systemMonitor.fanInfo.isEstimate
            }
            return true
        }
    }

    @ViewBuilder
    private func overviewTile(_ tile: OverviewTileID) -> some View {
        switch tile {
        case .cpu:
            metricTile(icon: tile.icon, label: "CPU",
                       value: "\(Int(systemMonitor.cpuUsage))%",
                       subtitle: "\(ProcessInfo.processInfo.processorCount) cores",
                       color: cpuColor(systemMonitor.cpuUsage),
                       trend: .history(systemMonitor.cpuHistory, domain: 0...100),
                       tab: .cpu)
        case .memory:
            metricTile(icon: tile.icon, label: tile.label,
                       value: "\(Int(memPercent))%",
                       subtitle: String(format: "%.0f / %.0f GB", systemMonitor.memoryUsage.used, systemMonitor.memoryUsage.total),
                       color: memColor(memPercent),
                       trend: .history(systemMonitor.memoryHistory, domain: 0...100),
                       tab: .memory)
        case .disk:
            // Coloured by how full the disk is, like CPU and Memory, so a nearly
            // full disk no longer looks the same as an empty one.
            metricTile(icon: tile.icon, label: tile.label,
                       value: "\(Int(diskPercent))%",
                       subtitle: "\(gbString(systemMonitor.diskUsage.free)) free",
                       color: diskColor(diskPercent),
                       trend: .level(diskPercent / 100),
                       spokenValue: "\(Int(diskPercent)) percent used",
                       tab: .disk)
        case .network:
            let down = networkRate(systemMonitor.networkUsage.download)
            let up = networkRate(systemMonitor.networkUsage.upload)
            OverviewTile(icon: tile.icon, label: tile.label,
                         lines: [.init(symbol: "arrow.down", value: down.value, unit: down.unit),
                                 .init(symbol: "arrow.up", value: up.value, unit: up.unit)],
                         subtitle: interfaceName, color: .primary,
                         trend: .history(systemMonitor.downloadHistory),
                         spokenValue: "Download \(down.value) \(down.unit), upload \(up.value) \(up.unit)",
                         destination: "Network") { onSelectTab(.network) }
        case .power:
            metricTile(icon: tile.icon, label: tile.label,
                       value: "\(Int(totalWatts))W",
                       subtitle: systemMonitor.dcInPower > 0 ? "DC in" : "System",
                       color: systemMonitor.thermalProfile.powerColor(totalWatts),
                       trend: .history(systemMonitor.powerHistory),
                       spokenValue: "\(Int(totalWatts)) watts",
                       tab: .power)
        case .battery:
            let battery = systemMonitor.batteryInfo
            if battery.present {
                let pct = battery.chargeLevel
                metricTile(icon: battery.isCharging ? "bolt.fill" : "battery.100",
                           label: tile.label,
                           value: "\(Int(pct))%",
                           subtitle: battery.isCharging ? "Charging" : "On battery",
                           color: pct < 20 ? .red : pct < 40 ? .orange : .green,
                           trend: .level(pct / 100),
                           tab: .battery)
            } else {
                cpuTempMetric
            }
        case .cpuTemp:
            cpuTempMetric
        case .fan:
            let rpm = systemMonitor.fanInfo.rpm
            metricTile(icon: tile.icon, label: "Fan",
                       value: rpm >= 1000 ? String(format: "%.1fk", rpm / 1000) : "\(Int(rpm))",
                       subtitle: "RPM", color: .teal,
                       trend: .history(systemMonitor.fanHistory),
                       spokenValue: "\(Int(rpm)) RPM",
                       tab: .cpu)
        case .uptime:
            metricTile(icon: tile.icon, label: tile.label,
                       value: formatUptime(systemMonitor.systemInfo.uptime),
                       subtitle: "Since \(formatBootTime(systemMonitor.systemInfo.bootTime))",
                       color: .primary, tab: nil)
        }
    }

    // Temperature and fans live on the CPU tab.
    private var cpuTempMetric: some View {
        metricTile(icon: OverviewTileID.cpuTemp.icon, label: OverviewTileID.cpuTemp.label,
                   value: formatTemp(systemMonitor.cpuTemperature),
                   subtitle: "CPU die",
                   color: systemMonitor.thermalProfile.temperatureColor(systemMonitor.cpuTemperature),
                   trend: .history(systemMonitor.cpuTemperatureHistory),
                   tab: .cpu)
    }

    @ViewBuilder
    private func systemDetailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: Theme.FontSize.caption))
                .foregroundStyle(.secondary)
            Spacer()
            if value.isEmpty {
                Text("Loading...")
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                CopyableValue(value: value, name: label) {
                    Text(value)
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }

    private var shortOSVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        return "macOS \(version.majorVersion).\(version.minorVersion)\(patch)"
    }

    /// A single-value tile. A tile with a tab opens it when clicked.
    private func metricTile(icon: String, label: String, value: String, subtitle: String, color: Color,
                            trend: OverviewTileTrend = .none, spokenValue: String? = nil,
                            tab: MenuBarDropdownView.MonitorTab?) -> some View {
        OverviewTile(icon: icon, label: label, lines: [.init(value: value)],
                     subtitle: subtitle, color: color, trend: trend, spokenValue: spokenValue,
                     destination: tab?.rawValue,
                     action: tab.map { tab in { onSelectTab(tab) } })
    }

    private func networkRate(_ bytesPerSecond: Double) -> (value: String, unit: String) {
        NetworkFormatter.formatNetworkValue(bytesPerSecond,
                                            unitType: preferences.networkUnit == .bits ? .bits : .bytes,
                                            autoScale: preferences.autoScaleNetwork)
    }

    private var interfaceName: String {
        preferences.selectedNetworkInterface == "All" ? "All interfaces" : preferences.selectedNetworkInterface
    }

    private func gbString(_ gb: Double) -> String {
        gb >= 1000 ? String(format: "%.1f TB", gb / 1000) : String(format: "%.0f GB", gb)
    }

    private var cardBackground: some View {
        CardBackground()
    }

    private func formatUptime(_ uptime: TimeInterval) -> String {
        let t = Int(uptime)
        let d = t / 86400; let h = (t % 86400) / 3600; let m = (t % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        return "\(m)m"
    }

    private func relativeString(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func formatTemp(_ celsius: Double) -> String {
        preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    private func cpuColor(_ usage: Double) -> Color {
        StatColorScale.cpu(usage)
    }

    private func memColor(_ pct: Double) -> Color {
        StatColorScale.memory(pct)
    }

    private func diskColor(_ pct: Double) -> Color {
        StatColorScale.disk(pct)
    }
}

// Battery Section - dedicated tab for laptops
struct BatterySectionView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let battery = systemMonitor.batteryInfo

            // Charge card
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: batteryIcon(battery.chargeLevel, charging: battery.isCharging))
                        .font(.system(size: Theme.FontSize.headline))
                        .foregroundStyle(batteryColor(battery.chargeLevel))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Battery")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        Text(battery.isCharging ? "Charging" : (battery.isPluggedIn ? "Plugged In" : "On Battery"))
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(format: "%.0f%%", battery.chargeLevel))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(batteryColor(battery.chargeLevel))
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)

                ProgressView(value: battery.chargeLevel, total: 100)
                    .tint(batteryColor(battery.chargeLevel))
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.bottom, Theme.Spacing.md)

                if battery.timeRemaining != 0 {
                    HStack {
                        Text(battery.isCharging ? "Time to Full" : "Time Remaining")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(battery.timeRemaining < 0 ? "Calculating…" : formatMinutes(battery.timeRemaining))
                            .font(.system(size: Theme.FontSize.caption, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.bottom, Theme.Spacing.md)
                }
            }
            .background(cardBackground)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.lg)

            // Health & stats grid
            let hasExtraStats = battery.cycleCount > 0
                || (battery.maxCapacity > 0 && battery.maxCapacity <= 100)
                || battery.temperature > 0
                || (battery.amperage != 0 && battery.voltage > 0)
            if hasExtraStats {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    if battery.cycleCount > 0 {
                        batteryStat(label: "Cycles", value: "\(battery.cycleCount)",
                                    icon: "arrow.triangle.2.circlepath", color: .blue)
                    }
                    if battery.maxCapacity > 0 && battery.maxCapacity <= 100 {
                        batteryStat(label: "Health", value: "\(battery.maxCapacity)%",
                                    icon: "heart.fill", color: healthColor(battery.maxCapacity))
                    }
                    if battery.temperature > 0 {
                        batteryStat(label: "Temp", value: formatTemp(battery.temperature),
                                    icon: "thermometer.medium",
                                    color: systemMonitor.thermalProfile.temperatureColor(battery.temperature))
                    }
                    if battery.amperage != 0 && battery.voltage > 0 {
                        let watts = abs(battery.amperage / 1000.0 * battery.voltage / 1000.0)
                        let charging = battery.amperage > 0
                        batteryStat(label: charging ? "Charge Rate" : "Discharge",
                                    value: String(format: "%.1f W", watts),
                                    icon: charging ? "bolt.fill" : "minus.plus.batteryblock",
                                    color: charging ? .green : .orange)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // Adapter card
            let adapter = systemMonitor.powerConsumptionInfo.adapterInfo
            if adapter.isConnected && adapter.wattage > 0 {
                HStack(spacing: 12) {
                    Image(systemName: "powerplug.fill")
                        .font(.system(size: Theme.FontSize.headline))
                        .foregroundStyle(Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Power Adapter")
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                        let label = adapter.model.isEmpty || adapter.model == "Unknown"
                            ? "\(adapter.wattage)W \(adapter.type)"
                            : adapter.model
                        Text(label)
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("\(adapter.wattage)W")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.green)
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(cardBackground)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            Spacer().frame(height: 16)
        }
    }

    @ViewBuilder
    private func batteryStat(label: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: Theme.FontSize.label))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control)
            .fill(Color(NSColor.controlBackgroundColor).opacity(0.5)))
    }

    private var cardBackground: some View {
        CardBackground()
    }

    private func batteryIcon(_ pct: Double, charging: Bool) -> String {
        if charging { return "battery.100.bolt" }
        switch pct {
        case 0..<12.5:    return "battery.0"
        case 12.5..<37.5: return "battery.25"
        case 37.5..<62.5: return "battery.50"
        case 62.5..<87.5: return "battery.75"
        default:          return "battery.100"
        }
    }

    private func batteryColor(_ pct: Double) -> Color {
        switch pct {
        case 0..<20: return .red
        case 20..<40: return .orange
        default: return .green
        }
    }

    private func healthColor(_ pct: Int) -> Color {
        switch pct {
        case 80...: return .green
        case 60..<80: return .yellow
        default: return .orange
        }
    }

    private func formatTemp(_ celsius: Double) -> String {
        preferences.temperatureUnit == .fahrenheit
            ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(celsius))
            : String(format: "%.0f°C", celsius)
    }

    private func formatMinutes(_ minutes: Double) -> String {
        let m = Int(minutes)
        if m <= 0 { return "--" }
        return m < 60 ? "\(m)m" : "\(m / 60)h \(m % 60)m"
    }
}

// A helper view for the menu bar label to handle initialization.
struct MenuBarLabelView: View {
    @ObservedObject var imageManager: MenuBarImageManager
    var systemMonitor: SystemMonitor
    var preferences: PreferencesManager
    var statsHistory: StatsHistoryLogger

    @State private var cancellables = Set<AnyCancellable>()
    // Reflects the menu bar's own appearance, which the snapshot can't see.
    @Environment(\.colorScheme) private var colorScheme

    private var menuBarSummary: String {
        var parts = ["Mac Stats", "CPU \(Int(systemMonitor.cpuUsage)) percent"]
        if systemMonitor.memoryUsage.total > 0 {
            let memory = systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100
            parts.append("memory \(Int(memory)) percent")
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        Group {
            if let image = imageManager.menuBarImage {
                // The item is a rendered image, so VoiceOver needs the readings as text.
                Image(nsImage: image)
                    .accessibilityLabel(menuBarSummary)
            } else {
                Text("...")
            }
        }
        .onChange(of: colorScheme, initial: true) { _, newScheme in
            imageManager.setMenuBarAppearance(isLight: newScheme == .light)
        }
        .onAppear {
            // Initialize dependencies.
            systemMonitor.preferences = preferences
            ExternalIPManager.shared.setPreferences(preferences)
            statsHistory.start(monitor: systemMonitor)
            PeerStatsService.shared.start(monitor: systemMonitor, preferences: preferences)

            imageManager.updateDependencies(
                systemMonitor: systemMonitor,
                preferences: preferences
            )
            
            // Subscribe to system monitor changes to update menu bar image
            systemMonitor.didUpdate
                .sink { _ in
                    DispatchQueue.main.async {
                        imageManager.forceImageUpdate()
                    }
                }
                .store(in: &cancellables)
            
            // Network interface changes should trigger a refresh
            preferences.$selectedNetworkInterface
                .sink { _ in
                    systemMonitor.refreshAllData()
                }
                .store(in: &cancellables)
            
            // Perform the first data load.
            systemMonitor.refreshAllData()

            #if DEBUG
            DebugSnapshots.runIfRequested(monitor: systemMonitor, preferences: preferences, history: statsHistory)
            #endif
            
            // Schedule additional updates to ensure image gets refreshed
            // after data has been loaded
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                imageManager.forceImageUpdate()
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                imageManager.forceImageUpdate()
            }
        }
    }
}
