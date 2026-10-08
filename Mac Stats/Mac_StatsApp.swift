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
                .onAppear { systemMonitor.viewerDidAppear() }
                .onDisappear { systemMonitor.viewerDidDisappear() }
        } label: {
            // The view for the menu bar icon itself
            MenuBarLabelView(imageManager: imageManager, systemMonitor: systemMonitor, preferences: preferences, statsHistory: statsHistory)
        }
        .menuBarExtraStyle(.window)

        // Main stats window - choice between card-based or tabbed layout
        Window("Mac Stats", id: "main") {
            Group {
                if preferences.useTabbedView {
                    TabbedStatsView()
                        .environmentObject(imageManager)
                } else {
                    CardBasedStatsView()
                        .environmentObject(imageManager)
                }
            }
            .environment(systemMonitor)
            .environmentObject(preferences)
            .environmentObject(ExternalIPManager.shared)
            .environmentObject(wifiManager)
            .onAppear {
                // Ensure SystemMonitor is properly initialized when main window appears
                initializeSystemMonitor()
                systemMonitor.viewerDidAppear()
            }
            .onDisappear {
                systemMonitor.viewerDidDisappear()
            }
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Window("History", id: "history") {
            HistoryView(statsHistory: statsHistory)
                .environmentObject(preferences)
        }
        .defaultPosition(.center)

        // Settings window
        Window("Settings", id: "settings") {
            SettingsView(statsHistory: statsHistory)
                .environmentObject(preferences)
                .environment(systemMonitor)
                .environmentObject(ExternalIPManager.shared)
                .environmentObject(wifiManager)
                .frame(width: 450, height: 600)
                .onAppear { systemMonitor.viewerDidAppear() }
                .onDisappear { systemMonitor.viewerDidDisappear() }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
                    // Ensure settings window stays prominent
                    if let window = notification.object as? NSWindow, window.title == "Settings" {
                        window.level = .floating
                    }
                }
        }
        .windowResizability(.contentSize)
        .defaultPosition(.topTrailing)
    }
    
    private func initializeSystemMonitor() {
        // Set preferences reference
        systemMonitor.preferences = preferences
        
        // Initialize external IP manager
        ExternalIPManager.shared.setPreferences(preferences)
        
        // Initialize WiFi manager
        wifiManager.refreshWiFiInfo()
        
        // Force a data refresh
        systemMonitor.refreshAllData()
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

// Shared thresholds for the dropdown's CPU/Memory/Disk tabs and the Overview tab.
// These used to be copy-pasted as separate private functions in each section
// (CPUSectionView.cpuColor, OverviewSectionView.cpuColor, etc.) — identical today,
// but nothing enforced that, so a future tweak to one copy could quietly leave the
// dropdown showing two different colors for the same CPU reading depending on tab.
enum StatColorScale {
    static func cpu(_ usage: Double) -> Color {
        switch usage {
        case 0..<30: return .green
        case 30..<60: return .blue
        case 60..<80: return .orange
        default: return .red
        }
    }

    static func memory(_ percent: Double) -> Color {
        switch percent {
        case 0..<50: return .green
        case 50..<70: return .blue
        case 70..<85: return .orange
        default: return .red
        }
    }

    static func disk(_ percent: Double) -> Color {
        switch percent {
        case 0..<60: return .mint
        case 60..<80: return .orange
        default: return .red
        }
    }
}

// New dropdown menu view for the menu bar extra
struct MenuBarDropdownView: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    @AppStorage("lastMenuTab") private var selectedTab: MonitorTab = .overview
    @Namespace private var tabHighlightNS
    @State private var performanceExtras = PerformanceExtrasMonitor()
    @State private var storageExtras = StorageExtrasMonitor()
    @State private var bluetoothBatteries = BluetoothBatteryMonitor()
    @State private var systemDetails = SystemDetailsMonitor()

    enum MonitorTab: String, CaseIterable {
        case overview = "Overview"
        case cpu = "CPU"
        case memory = "Memory"
        case network = "Network"
        case disk = "Disk"
        case power = "Power"
        case battery = "Battery"

        var icon: String {
            switch self {
            case .overview: return "square.grid.2x2.fill"
            case .cpu:      return "cpu.fill"
            case .memory:   return "memorychip.fill"
            case .network:  return "antenna.radiowaves.left.and.right"
            case .disk:     return "internaldrive.fill"
            case .power:    return "bolt.fill"
            case .battery:  return "battery.100"
            }
        }
    }

    private var visibleTabs: [MonitorTab] {
        MonitorTab.allCases.filter { $0 != .battery || systemMonitor.batteryInfo.present }
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            tabBar
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.sm)

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                Group {
                    switch selectedTab {
                    case .overview:
                        OverviewSectionView(systemDetails: systemDetails)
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
                    }
                }
                .animation(.easeInOut(duration: 0.18), value: selectedTab)
            }
            .scrollBounceBehavior(.basedOnSize)

            Divider()

            footer
        }
        // Reverted: tried .frame(minHeight:maxHeight:) here to let height follow
        // each tab's content, but SwiftUI's ScrollView doesn't report an ideal
        // height up through MenuBarExtra's .window presentation — every tab
        // collapsed to the 320pt floor instead of sizing to its own content.
        // Back to the known-good fixed size.
        .frame(width: 350, height: 620)
        .background(.thickMaterial)
        .onAppear {
            bluetoothBatteries.preferences = preferences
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
                FooterIconButton(systemName: "macwindow", help: "Open Main Window") {
                    openWindow(id: "main")
                    dismissMenu()
                }
                FooterIconButton(systemName: "chart.xyaxis.line", help: "Open History") {
                    openWindow(id: "history")
                    dismissMenu()
                }
                FooterIconButton(systemName: "gearshape", help: "Open Settings") {
                    openWindow(id: "settings")
                    dismissMenu()
                }
                FooterIconButton(systemName: "power", help: "Quit Mac Stats", hoverTint: .red) {
                    NSApplication.shared.terminate(nil)
                }
            }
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

    private func dismissMenu() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NSApp.sendAction(Selector(("dismiss:")), to: nil, from: nil)
        }
    }

    // Thresholds mirror StatColorScale's "red" tier so the tab-bar alert dot
    // agrees with whatever color that same metric is drawn in once you open it.
    private func hasAlert(_ tab: MonitorTab) -> Bool {
        switch tab {
        case .cpu:
            return systemMonitor.cpuUsage >= 80
        case .memory:
            guard systemMonitor.memoryUsage.total > 0 else { return false }
            let pct = (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
            return pct >= 85
        case .disk:
            guard systemMonitor.diskUsage.total > 0 else { return false }
            let pct = ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100
            return pct >= 80
        case .battery:
            return systemMonitor.batteryInfo.present
                && !systemMonitor.batteryInfo.isCharging
                && systemMonitor.batteryInfo.chargeLevel < 20
        case .overview, .network, .power:
            return false
        }
    }
}

/// Gives the selected tab an accent-tinted glass pill that morphs between tabs.
private struct SelectedTabGlass: ViewModifier {
    let isSelected: Bool
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if isSelected {
            content
                .glassEffect(.regular.tint(Color.accentColor.opacity(0.3)).interactive(),
                             in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                .glassEffectID("selectedTabPill", in: namespace)
        } else {
            content
        }
    }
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
                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                        .fill(hoverTint.opacity(isHovering ? 0.12 : 0))
                )
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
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
                // CPU Usage Display
                HStack(alignment: .top, spacing: 16) {
                    // Large percentage with circular progress
                    ZStack {
                        // Background circle
                        Circle()
                            .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                            .frame(width: 90, height: 90)
                        
                        // Progress circle
                        Circle()
                            .trim(from: 0, to: systemMonitor.cpuUsage / 100)
                            .stroke(
                                cpuColor(systemMonitor.cpuUsage),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .frame(width: 90, height: 90)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.5), value: systemMonitor.cpuUsage)
                        
                        // Percentage text
                        VStack(spacing: 2) {
                            Text(String(format: "%.0f", systemMonitor.cpuUsage))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(cpuColor(systemMonitor.cpuUsage))
                            Text("%")
                                .font(.system(size: Theme.FontSize.body, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    // Temperature and details
                    VStack(alignment: .leading, spacing: 12) {
                        // Temperature badge
                        HStack(spacing: 6) {
                            Image(systemName: "thermometer.medium")
                                .font(.system(size: Theme.FontSize.body))
                                .foregroundStyle(temperatureColor(systemMonitor.cpuTemperature))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Temperature")
                                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                                
                                Text(formatTemp(systemMonitor.cpuTemperature))
                                    .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .rounded))
                                    .foregroundStyle(temperatureColor(systemMonitor.cpuTemperature))
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                            }
                        }
                        .padding(Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
                        )
                        
                        // Usage status
                        HStack(spacing: 4) {
                            Circle()
                                .fill(cpuColor(systemMonitor.cpuUsage))
                                .frame(width: 6, height: 6)
                            Text(cpuStatus(systemMonitor.cpuUsage))
                                .font(.system(size: Theme.FontSize.label, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Spacer()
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
                        CPUSparklineView(data: systemMonitor.cpuHistory)
                            .frame(height: 50)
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

                // Load averages
                if systemMonitor.cpuLoadAverages.one > 0 {
                    Divider().opacity(0.3).padding(.horizontal, Theme.Spacing.lg)
                    HStack(spacing: 0) {
                        Text("Load Avg")
                            .font(.system(size: Theme.FontSize.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        ForEach([(systemMonitor.cpuLoadAverages.one, "1m"),
                                 (systemMonitor.cpuLoadAverages.five, "5m"),
                                 (systemMonitor.cpuLoadAverages.fifteen, "15m")], id: \.1) { value, label in
                            VStack(spacing: 2) {
                                Text(String(format: "%.2f", value))
                                    .font(.system(size: Theme.FontSize.label, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(value > 4 ? Color.red : value > 2 ? Color.orange : Color.primary)
                                Text(label)
                                    .font(.system(size: Theme.FontSize.caption))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 44)
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.md)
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

                // Thermal pressure
                Divider().opacity(0.3).padding(.horizontal, Theme.Spacing.lg)
                HStack(spacing: 0) {
                    Text("Thermal Pressure")
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle()
                            .fill(thermalPressureColor(systemMonitor.fanInfo.thermalPressure))
                            .frame(width: 6, height: 6)
                        Text(systemMonitor.fanInfo.thermalPressure)
                            .font(.system(size: Theme.FontSize.label, weight: .semibold))
                            .foregroundStyle(thermalPressureColor(systemMonitor.fanInfo.thermalPressure))
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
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
                        SparklineView(data: extras.gpuHistory,
                                      lineColor: .orange,
                                      lineWidth: 1.2,
                                      fixedMin: 0,
                                      fixedMax: 100)
                            .frame(height: 24)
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
                        MemorySparklineView(data: systemMonitor.memoryHistory)
                            .frame(height: 50)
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
    let openWindow: OpenWindowAction
    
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
                            Text(systemMonitor.localIPAddress)
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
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
                            Text(externalIPManager.externalIP)
                                .font(.system(size: Theme.FontSize.headline, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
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

                                if wifiManager.wifiInfo.linkSpeedMbps > 0 {
                                    Text(wifiManager.formattedLinkSpeed())
                                        .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if !wifiManager.wifiInfo.wifiStandard.isEmpty || !wifiManager.wifiInfo.channelWidth.isEmpty {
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
                                }
                            }
                        }

                        Spacer()

                        // Signal quality bar
                        VStack(spacing: 2) {
                            signalStrengthBars(quality: wifiManager.wifiInfo.linkQuality)
                            Text("\(wifiManager.wifiInfo.signalStrength) dBm")
                                .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(Theme.Spacing.md)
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

// Network Sparkline View
struct NetworkSparklineView: View {
    let data: [Double]
    let color: Color
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                // Gradient fill
                LinearGradient(
                    colors: [
                        color.opacity(0.3),
                        color.opacity(0.1),
                        color.opacity(0.05)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .mask(
                    areaPath(in: geometry.size)
                )
                
                // Line path
                linePath(in: geometry.size)
                    .stroke(
                        color,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color.black.opacity(0.05))
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }
    
    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            
            // Convert to Mbps and find max
            let mbpsData = data.map { ($0 * 8) / 1_000_000 }
            let maxValue = max(mbpsData.max() ?? 1, 0.1)
            let stepX = size.width / CGFloat(max(mbpsData.count - 1, 1))
            let stepY = size.height
            
            path.move(to: CGPoint(
                x: 0,
                y: stepY - (CGFloat(mbpsData[0]) / CGFloat(maxValue)) * stepY
            ))
            
            for (index, value) in mbpsData.enumerated() {
                let x = CGFloat(index) * stepX
                let y = stepY - (CGFloat(value) / CGFloat(maxValue)) * stepY
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
    }
    
    private func areaPath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            
            let mbpsData = data.map { ($0 * 8) / 1_000_000 }
            let maxValue = max(mbpsData.max() ?? 1, 0.1)
            let stepX = size.width / CGFloat(max(mbpsData.count - 1, 1))
            let stepY = size.height
            
            path.move(to: CGPoint(x: 0, y: stepY))
            path.addLine(to: CGPoint(
                x: 0,
                y: stepY - (CGFloat(mbpsData[0]) / CGFloat(maxValue)) * stepY
            ))
            
            for (index, value) in mbpsData.enumerated() {
                let x = CGFloat(index) * stepX
                let y = stepY - (CGFloat(value) / CGFloat(maxValue)) * stepY
                path.addLine(to: CGPoint(x: x, y: y))
            }
            
            path.addLine(to: CGPoint(x: size.width, y: stepY))
            path.closeSubpath()
        }
    }
}

// CPU Sparkline View - Enhanced with gradient fill
struct CPUSparklineView: View {
    let data: [Double]
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                // Background grid lines
                Path { path in
                    for i in 0...4 {
                        let y = geometry.size.height * CGFloat(i) / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.gray.opacity(0.1), style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                
                // Gradient fill
                LinearGradient(
                    colors: [
                        Color.blue.opacity(0.3),
                        Color.blue.opacity(0.1),
                        Color.blue.opacity(0.05)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .mask(
                    areaPath(in: geometry.size)
                )
                
                // Line path
                linePath(in: geometry.size)
                    .stroke(
                        LinearGradient(
                            colors: [Color.blue, Color.blue.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Color.black.opacity(0.05))
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }
    
    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            
            let maxValue = max(data.max() ?? 100, 1)
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            let stepY = size.height
            
            path.move(to: CGPoint(
                x: 0,
                y: stepY - (CGFloat(data[0]) / CGFloat(maxValue)) * stepY
            ))
            
            for (index, value) in data.enumerated() {
                let x = CGFloat(index) * stepX
                let y = stepY - (CGFloat(value) / CGFloat(maxValue)) * stepY
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
    }
    
    private func areaPath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            
            let maxValue = max(data.max() ?? 100, 1)
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            let stepY = size.height
            
            // Start at bottom left
            path.move(to: CGPoint(x: 0, y: stepY))
            
            // Draw line to first data point
            path.addLine(to: CGPoint(
                x: 0,
                y: stepY - (CGFloat(data[0]) / CGFloat(maxValue)) * stepY
            ))
            
            // Draw through all data points
            for (index, value) in data.enumerated() {
                let x = CGFloat(index) * stepX
                let y = stepY - (CGFloat(value) / CGFloat(maxValue)) * stepY
                path.addLine(to: CGPoint(x: x, y: y))
            }
            
            // Complete the area back to bottom
            path.addLine(to: CGPoint(x: size.width, y: stepY))
            path.closeSubpath()
        }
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

// Power Sparkline View
struct PowerSparklineView: View {
    let data: [Double]
    let maxWatts: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Path { path in
                    for i in 0...4 {
                        let y = geometry.size.height * CGFloat(i) / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.gray.opacity(0.1), style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))

                LinearGradient(
                    colors: [Color.yellow.opacity(0.3), Color.yellow.opacity(0.1), Color.yellow.opacity(0.05)],
                    startPoint: .top, endPoint: .bottom
                )
                .mask(areaPath(in: geometry.size))

                linePath(in: geometry.size)
                    .stroke(
                        LinearGradient(colors: [Color.yellow, Color.orange],
                                       startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Color.black.opacity(0.05)))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }

    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            let scale = max(maxWatts, data.max() ?? 1)
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            path.move(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / scale) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / scale) * size.height))
            }
        }
    }

    private func areaPath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            let scale = max(maxWatts, data.max() ?? 1)
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            path.move(to: CGPoint(x: 0, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / scale) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / scale) * size.height))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
    }
}

// Memory Sparkline View - mirrors CPUSparklineView with purple colouring
struct MemorySparklineView: View {
    let data: [Double]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Path { path in
                    for i in 0...4 {
                        let y = geometry.size.height * CGFloat(i) / 4
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                    }
                }
                .stroke(Color.gray.opacity(0.1), style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))

                LinearGradient(
                    colors: [Color.purple.opacity(0.3), Color.purple.opacity(0.1), Color.purple.opacity(0.05)],
                    startPoint: .top, endPoint: .bottom
                )
                .mask(areaPath(in: geometry.size))

                linePath(in: geometry.size)
                    .stroke(
                        LinearGradient(colors: [Color.purple, Color.purple.opacity(0.8)],
                                       startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Color.black.opacity(0.05)))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }

    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            path.move(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / 100) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / 100) * size.height))
            }
        }
    }

    private func areaPath(in size: CGSize) -> Path {
        Path { path in
            guard !data.isEmpty else { return }
            let stepX = size.width / CGFloat(max(data.count - 1, 1))
            path.move(to: CGPoint(x: 0, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / 100) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / 100) * size.height))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
    }
}

// Generic sparkline for any already-scaled rate data (MB/s, etc.)
struct GenericSparklineView: View {
    let data: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [color.opacity(0.3), color.opacity(0.05)],
                    startPoint: .top, endPoint: .bottom
                )
                .mask(areaPath(in: geometry.size))

                linePath(in: geometry.size)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Color.black.opacity(0.05)))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }

    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard data.count > 1 else { return }
            let maxVal = max(data.max() ?? 1, 0.001)
            let stepX = size.width / CGFloat(data.count - 1)
            path.move(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / maxVal) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / maxVal) * size.height))
            }
        }
    }

    private func areaPath(in size: CGSize) -> Path {
        Path { path in
            guard data.count > 1 else { return }
            let maxVal = max(data.max() ?? 1, 0.001)
            let stepX = size.width / CGFloat(data.count - 1)
            path.move(to: CGPoint(x: 0, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height - CGFloat(data[0] / maxVal) * size.height))
            for (i, v) in data.enumerated() {
                path.addLine(to: CGPoint(x: CGFloat(i) * stepX, y: size.height - CGFloat(v / maxVal) * size.height))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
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
                    PowerSparklineView(data: systemMonitor.powerHistory,
                                       maxWatts: systemMonitor.thermalProfile.powerRed)
                        .frame(height: 50)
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
                        SparklineView(data: extras.energyHistory, lineColor: .orange, lineWidth: 1.2)
                            .frame(height: 24)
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
                    Text(systemMonitor.systemInfo.macOSVersion)
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .foregroundStyle(.secondary)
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

            // Metrics grid — 3 columns, dynamic colors
            let battery = systemMonitor.batteryInfo
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                overviewMetric(icon: "cpu.fill", label: "CPU",
                               value: "\(Int(systemMonitor.cpuUsage))%",
                               color: cpuColor(systemMonitor.cpuUsage))
                overviewMetric(icon: "memorychip.fill", label: "Memory",
                               value: "\(Int(memPercent))%",
                               color: memColor(memPercent))
                overviewMetric(icon: "internaldrive.fill", label: "Disk",
                               value: "\(Int(diskPercent))%",
                               color: diskColor(diskPercent))
                overviewMetric(icon: "arrow.down", label: "Download",
                               value: downloadString(),
                               color: Theme.Identity.network)
                overviewMetric(icon: "bolt.fill", label: "Power",
                               value: "\(Int(totalWatts))W",
                               color: systemMonitor.thermalProfile.powerColor(totalWatts))
                if battery.present {
                    let pct = battery.chargeLevel
                    overviewMetric(icon: battery.isCharging ? "bolt.fill" : "battery.100",
                                   label: "Battery",
                                   value: "\(Int(pct))%",
                                   color: pct < 20 ? .red : pct < 40 ? .orange : .green)
                } else {
                    overviewMetric(icon: "thermometer.medium", label: "CPU Temp",
                                   value: formatTemp(systemMonitor.cpuTemperature),
                                   color: systemMonitor.thermalProfile.temperatureColor(systemMonitor.cpuTemperature))
                }
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.top, Theme.Spacing.md)

            // Time Machine card (if configured)
            if systemMonitor.timeMachineInfo.isConfigured {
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
            if !systemMonitor.topProcesses.isEmpty {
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
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(cardBackground)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
            }

            // System details — hostname, serial, build, displays
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: Theme.FontSize.label))
                        .foregroundStyle(.secondary)
                    Text("System")
                        .font(.system(size: Theme.FontSize.body, weight: .semibold))
                    Spacer()
                }

                HStack {
                    Text("Hostname")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(systemDetails.hostname.isEmpty ? "Loading..." : systemDetails.hostname)
                        .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                // Serial Number and Build were dropped from this quick-glance card —
                // they're static values that never change between glances, and they
                // were adding scroll length to the tab you land on by default. Both
                // are still available in the main window (TabbedStatsView's System tab).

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

            Spacer().frame(height: 16)
        }
        .onAppear { systemDetails.start() }
        .onDisappear { systemDetails.stop() }
    }

    @ViewBuilder
    private func overviewMetric(icon: String, label: String, value: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: Theme.FontSize.headline, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
            Text(label)
                .font(.system(size: Theme.FontSize.caption))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.md)
        .background(cardBackground)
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

    private func downloadString() -> String {
        let mbps = (systemMonitor.networkUsage.download * 8) / 1_000_000
        if mbps >= 1000 { return String(format: "%.1fG", mbps / 1000) }
        if mbps >= 1    { return String(format: "%.0fM", mbps) }
        return String(format: "%.0fK", mbps * 1000)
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

    var body: some View {
        Group {
            if let image = imageManager.menuBarImage {
                Image(nsImage: image)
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
