//
//  SettingsView.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI

/// The Settings window: one tab per area, so no tab is a long scroll.
struct SettingsView: View {
    let statsHistory: StatsHistoryLogger

    @State private var isTestingEmail = false
    @State private var testResultMessage = ""
    @State private var testResultColor: Color = .primary
    @State private var selectedTab: SettingsTab = .general

    enum SettingsTab: Int, Hashable {
        case general, menuBar, dropdown, thresholds, network, notifications
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsView(statsHistory: statsHistory)
                .tabItem { Label("General", systemImage: "gear") }
                .tag(SettingsTab.general)

            MenuBarSettingsView()
                .tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }
                .tag(SettingsTab.menuBar)

            DropdownSettingsView()
                .tabItem { Label("Dropdown", systemImage: "rectangle.grid.2x2") }
                .tag(SettingsTab.dropdown)

            ThresholdSettingsView()
                .tabItem { Label("Thresholds", systemImage: "gauge.with.dots.needle.67percent") }
                .tag(SettingsTab.thresholds)

            NetworkSettingsView()
                .tabItem { Label("Network", systemImage: "network") }
                .tag(SettingsTab.network)

            NotificationSettingsView(
                isTestingEmail: $isTestingEmail,
                testResultMessage: $testResultMessage,
                testResultColor: $testResultColor
            )
            .tabItem { Label("Notifications", systemImage: "bell") }
            .tag(SettingsTab.notifications)
        }
        .frame(width: 520, height: 600)
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager
    @Environment(\.openWindow) private var openWindow
    let statsHistory: StatsHistoryLogger

    /// The remote Macs found so far, plus the saved choice if that Mac is away.
    private var remoteMacNames: [String] {
        var names = PeerStatsService.shared.browser.peers.map(\.displayName)
        let chosen = preferences.menuBarRemoteMacName
        if !chosen.isEmpty && !names.contains(chosen) { names.append(chosen) }
        return names
    }

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at Startup", isOn: $preferences.launchAtStartup)
            }

            Section {
                Toggle(isOn: $preferences.shareStatsOnNetwork) {
                    Text("Share This Mac’s Stats on the Local Network")
                    Text("Other Macs running Mac Stats show this Mac under Remote Macs. Read-only, and only answered on local network addresses.")
                }
                RemoteMacsPasscodeRow()
                TextField(text: $preferences.remoteMacAddresses, prompt: Text("192.168.1.20, studio.example.com")) {
                    Text("Macs on Other Networks")
                    Text("Macs on this network are found automatically. List the addresses of any others, such as a Mac reached over a VPN, separated by commas.")
                }
                Picker(selection: $preferences.menuBarRemoteMacName) {
                    Text("How Many Are Answering").tag("")
                    ForEach(remoteMacNames, id: \.self) { name in
                        Text(name).tag(name)
                    }
                } label: {
                    Text("Menu Bar Item Shows")
                    Text("Turn the Remote Macs item on in the Menu Bar tab.")
                }
            } header: {
                Text("Remote Macs")
            }

            Section("Units") {
                Picker("Temperature", selection: $preferences.temperatureUnit) {
                    Text("Celsius (°C)").tag(TemperatureUnit.celsius)
                    Text("Fahrenheit (°F)").tag(TemperatureUnit.fahrenheit)
                }
                .pickerStyle(.segmented)
                .animation(nil, value: preferences.temperatureUnit)
            }

            Section("Update Interval") {
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("General Stats") {
                        Text("Every \(String(format: "%.1f", preferences.updateInterval)) seconds")
                            .monospacedDigit()
                    }
                    Slider(value: $preferences.updateInterval, in: 1...10, step: 0.5) {
                        Text("General stats update interval")
                    } minimumValueLabel: {
                        Text("1s")
                    } maximumValueLabel: {
                        Text("10s")
                    }
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("Power Consumption") {
                        Text("Every \(Int(preferences.powerUpdateInterval)) seconds")
                            .monospacedDigit()
                    }
                    Slider(value: $preferences.powerUpdateInterval, in: 5...300, step: 5) {
                        Text("Power consumption update interval")
                    } minimumValueLabel: {
                        Text("5s")
                    } maximumValueLabel: {
                        Text("300s")
                    }
                    .labelsHidden()
                }
            }

            Section("Stats History") {
                LabeledContent("Logged Samples") {
                    Text("\(statsHistory.rowCount)")
                        .monospacedDigit()
                }
                Text("Mac Stats quietly logs CPU, memory, disk, temperature, power, and battery once a minute to a CSV file, even when no window is open — up to about two weeks of history.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("View History…") {
                        openWindow(id: "history")
                    }
                    Button("Reveal in Finder") {
                        statsHistory.revealInFinder()
                    }
                    Button("Export…") {
                        statsHistory.exportCopy { _ in }
                    }
                }
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Menu Bar

struct MenuBarSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager
    @Environment(SystemMonitor.self) private var systemMonitor
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section {
                preview
            } header: {
                Text("Preview")
            } footer: {
                if MenuBarIconView.estimatedWidth(preferences: preferences) > 320 {
                    Label("This many stats may be too wide for the menu bar. On Macs with a notch or many menu bar items, some may be hidden. Try turning off charts or a few stats.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Section("Style") {
                Picker("Display", selection: $preferences.menuBarDisplayMode) {
                    ForEach(MenuBarDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.name).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                switch preferences.menuBarDisplayMode {
                case .all:
                    EmptyView()
                case .rotating:
                    Picker("Rotate Every", selection: $preferences.menuBarRotationInterval) {
                        Text("3 seconds").tag(3.0)
                        Text("5 seconds").tag(5.0)
                        Text("10 seconds").tag(10.0)
                    }
                    Text("Shows one of the stats below at a time, which saves room on Macs with a notch.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                case .compact:
                    Text("Shows a single gauge. The needle follows CPU load, and it turns yellow or red when CPU, memory, disk, temperature, or battery needs attention.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Picker("Labels", selection: $preferences.menuBarLabelStyle) {
                    ForEach(MenuBarLabelStyle.allCases, id: \.self) { style in
                        Text(style.name).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Colors", selection: $preferences.menuBarColorMode) {
                    ForEach(MenuBarColorMode.allCases, id: \.self) { mode in
                        Text(mode.name).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Chart Style", selection: $preferences.menuBarChartStyle) {
                    ForEach(MenuBarChartStyle.allCases, id: \.self) { style in
                        Text(style.name).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $preferences.menuBarMemoryByPressure) {
                    Text("Color Memory by Pressure")
                    Text("macOS keeps memory full on purpose. Pressure shows when the Mac is actually running short.")
                }
            }

            Section {
                List {
                    ForEach(preferences.menuBarStatOrder) { stat in
                        statRow(stat)
                    }
                    .onMove { from, to in
                        preferences.menuBarStatOrder.move(fromOffsets: from, toOffset: to)
                    }
                }
                .frame(height: 318)
            } header: {
                Text("Stats")
            } footer: {
                Text("Turn stats on or off and drag to set their order in the menu bar. A stat set to “Only when high” stays hidden until it reaches its warning level; if every stat is hidden, a single gauge is shown instead.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }

    /// One stat: name, its mini-chart option when it has one, and the on/off switch.
    private func statRow(_ stat: MenuBarStatID) -> some View {
        let isOn = binding(preferences.menuBarEnabledKeyPath(stat))
        return HStack(spacing: 10) {
            Label(stat.label, systemImage: stat.icon)
                .foregroundStyle(isOn.wrappedValue ? .primary : .secondary)
            Spacer()
            if isOn.wrappedValue {
                if PreferencesManager.supportsOnlyWhenHigh(stat) {
                    Toggle("Only when high", isOn: onlyWhenHighBinding(stat))
                        .toggleStyle(.checkbox)
                        .accessibilityLabel("Show \(stat.label) only when high")
                        .help(stat == .fanSpeed
                              ? "Hide fan speed until CPU temperature reaches its warning level"
                              : "Hide this stat until it reaches its warning level")
                }
                if let chartKeyPath = preferences.menuBarChartKeyPath(stat) {
                    Toggle("Chart", isOn: binding(chartKeyPath))
                        .toggleStyle(.checkbox)
                        .accessibilityLabel("\(stat.label) chart")
                }
            }
            Toggle(stat.label, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func onlyWhenHighBinding(_ stat: MenuBarStatID) -> Binding<Bool> {
        Binding(
            get: { preferences.menuBarOnlyWhenHigh.contains(stat) },
            set: { isOn in
                if isOn {
                    preferences.menuBarOnlyWhenHigh.insert(stat)
                } else {
                    preferences.menuBarOnlyWhenHigh.remove(stat)
                }
            }
        )
    }

    private func binding(_ keyPath: ReferenceWritableKeyPath<PreferencesManager, Bool>) -> Binding<Bool> {
        Binding(
            get: { preferences[keyPath: keyPath] },
            set: { preferences[keyPath: keyPath] = $0 }
        )
    }

    /// The menu bar item drawn live on a strip that stands in for the menu bar,
    /// so every style and stat change is visible without leaving Settings.
    private var preview: some View {
        let isLight = colorScheme == .light
        return ViewThatFits(in: .horizontal) {
            previewItem(isLight: isLight)
            ScrollView(.horizontal, showsIndicators: false) {
                previewItem(isLight: isLight)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isLight ? Color.white.opacity(0.7) : Color.black.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Menu bar preview")
    }

    @ViewBuilder
    private func previewItem(isLight: Bool) -> some View {
        if preferences.menuBarDisplayMode == .rotating {
            let interval = max(preferences.menuBarRotationInterval, 1)
            TimelineView(.periodic(from: .now, by: interval)) { context in
                MenuBarIconView(isLightBar: isLight,
                                rotationIndex: Int(context.date.timeIntervalSinceReferenceDate / interval))
            }
        } else {
            MenuBarIconView(isLightBar: isLight)
        }
    }
}

// MARK: - Dropdown

struct DropdownSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager

    var body: some View {
        Form {
            Section("Navigation") {
                Picker("Style", selection: $preferences.dropdownNavigationStyle) {
                    ForEach(DropdownNavigationStyle.allCases, id: \.self) { style in
                        Text(style.name).tag(style)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                List {
                    ForEach(preferences.overviewTileOrder) { tile in
                        HStack(spacing: 10) {
                            Label(tile.label, systemImage: tile.icon)
                                .foregroundStyle(preferences.overviewEnabledTiles.contains(tile) ? .primary : .secondary)
                            Spacer()
                            Toggle(tile.label, isOn: overviewTileBinding(tile))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }
                    }
                    .onMove { from, to in
                        preferences.overviewTileOrder.move(fromOffsets: from, toOffset: to)
                    }
                }
                .frame(height: 262)
            } header: {
                Text("Overview Tiles")
            } footer: {
                Text("Turn tiles on or off and drag to set their order. Click a tile in the dropdown to open its tab. On Macs without a battery, the Battery tile shows CPU temperature instead.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section("Overview Cards") {
                Toggle("Time Machine", isOn: $preferences.showOverviewTimeMachine)
                Toggle("Top Processes", isOn: $preferences.showOverviewTopProcesses)
                Toggle("System Details", isOn: $preferences.showOverviewSystem)
            }
        }
        .formStyle(.grouped)
    }

    private func overviewTileBinding(_ tile: OverviewTileID) -> Binding<Bool> {
        Binding(
            get: { preferences.overviewEnabledTiles.contains(tile) },
            set: { isOn in
                if isOn {
                    preferences.overviewEnabledTiles.insert(tile)
                } else {
                    preferences.overviewEnabledTiles.remove(tile)
                }
            }
        )
    }
}

// MARK: - Thresholds

struct ThresholdSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager

    var body: some View {
        Form {
            Section {
                thresholdRows("CPU", systemImage: "cpu", level: $preferences.thresholds.cpu)
            } header: {
                Text("CPU Usage")
            }

            Section("Memory Used") {
                thresholdRows("Memory", systemImage: "memorychip", level: $preferences.thresholds.memory)
            }

            Section {
                thresholdRows("Disk", systemImage: "internaldrive", level: $preferences.thresholds.disk)
            } header: {
                Text("Disk Used")
            } footer: {
                Text("These set where a reading changes colour in the menu bar item, the dropdown, and the Overview tiles, and when a tab shows its red alert dot. Temperature and power use limits specific to this Mac model and aren't adjustable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                Button("Reset to Defaults") {
                    preferences.thresholds = .default
                }
                .disabled(preferences.thresholds == .default)
            }
        }
        .formStyle(.grouped)
    }

    /// Warning and critical sliders for one metric. Moving either one pushes
    /// the other so critical always stays above warning.
    @ViewBuilder
    private func thresholdRows(_ name: String, systemImage: String, level: Binding<StatThresholds.Level>) -> some View {
        let gap = StatThresholds.minimumGap
        thresholdSlider("Warning", color: .orange, name: name,
                        value: Binding(
                            get: { level.wrappedValue.warning },
                            set: { newValue in
                                level.wrappedValue.warning = newValue
                                if level.wrappedValue.critical < newValue + gap {
                                    level.wrappedValue.critical = newValue + gap
                                }
                            }),
                        range: StatThresholds.warningRange)
        thresholdSlider("Critical", color: .red, name: name,
                        value: Binding(
                            get: { level.wrappedValue.critical },
                            set: { newValue in
                                level.wrappedValue.critical = newValue
                                if level.wrappedValue.warning > newValue - gap {
                                    level.wrappedValue.warning = newValue - gap
                                }
                            }),
                        range: StatThresholds.criticalRange)
    }

    private func thresholdSlider(_ title: String, color: Color, name: String,
                                 value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(title)
            }
            .frame(width: 90, alignment: .leading)

            Slider(value: value, in: range, step: 5) {
                Text("\(name) \(title.lowercased()) threshold")
            }
            .labelsHidden()

            Text("\(Int(value.wrappedValue))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

struct NetworkSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager
    @Environment(SystemMonitor.self) private var systemMonitor
    
    // Use local state instead of directly observing ExternalIPManager to avoid cycles
    @State private var currentIP: String = ""
    @State private var lastUpdated: Date?
    @State private var isRefreshing: Bool = false
    
    // Cache network interfaces to avoid repeated access to systemMonitor
    @State private var cachedNetworkInterfaces: [String] = []
    
    var body: some View {
        Form {
            Section("Monitoring Mode") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Network Monitoring")
                        .font(.headline)
                    
                    Picker("Network Monitoring", selection: $preferences.networkMonitoringMode) {
                        Text("Interface-based").tag(NetworkMonitoringMode.interface)
                        Text("Process-based").tag(NetworkMonitoringMode.process)
                    }
                    .pickerStyle(.segmented)
                    .animation(nil, value: preferences.networkMonitoringMode)
                    
                    Text(preferences.networkMonitoringMode.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                
                if preferences.networkMonitoringMode == .process {
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.blue)
                            .font(.subheadline)
                        Text("Process monitoring may require elevated permissions for detailed data.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            
            if preferences.networkMonitoringMode == .interface {
                Section("Network Interface") {
                    Picker("Interface", selection: $preferences.selectedNetworkInterface) {
                        Text("All Interfaces").tag("All")
                        ForEach(cachedNetworkInterfaces, id: \.self) { interface in
                            Text(interface).tag(interface)
                        }
                    }
                    .pickerStyle(.menu)
                    .animation(nil, value: preferences.selectedNetworkInterface)
                    
                    Button("Refresh Interfaces") {
                        refreshNetworkInterfaces()
                    }
                }
            }
            
            Section("Display Units") {
                Picker("Network Units", selection: $preferences.networkUnit) {
                    Text("Bytes").tag(NetworkUnit.bytes)
                    Text("Bits").tag(NetworkUnit.bits)
                }
                .pickerStyle(.segmented)
                .animation(nil, value: preferences.networkUnit)
                
                Toggle("Auto Scale Units", isOn: $preferences.autoScaleNetwork)
            }
            
            Section("Notification Settings") {
                Toggle("Enable IP Change Notifications", isOn: $preferences.ipChangeNotificationEnabled)
                
                if preferences.ipChangeNotificationEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Notification Throttle")
                            Spacer()
                            Text(formatNotificationInterval(preferences.ipChangeNotificationInterval))
                                .foregroundStyle(.secondary)
                        }
                        
                        Slider(value: $preferences.ipChangeNotificationInterval, in: 60...3600, step: 60) {
                            Text("Notification Interval")
                        } minimumValueLabel: {
                            Text("1m")
                                .font(.subheadline)
                        } maximumValueLabel: {
                            Text("60m")
                                .font(.subheadline)
                        }
                        .disabled(!preferences.ipChangeNotificationEnabled)
                        
                        Text("Minimum time between notifications to prevent spam")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            Section("Scheduled IP Checking") {
                Toggle("Enable Scheduled IP Checks", isOn: $preferences.scheduledIPCheckEnabled)
                
                if preferences.scheduledIPCheckEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Check Every")
                            Spacer()
                            Text(formatTimeInterval(preferences.scheduledIPCheckInterval))
                                .foregroundStyle(.secondary)
                        }
                        
                        Slider(value: $preferences.scheduledIPCheckInterval, in: 300...7200, step: 300) {
                            Text("Check Interval")
                        } minimumValueLabel: {
                            Text("5m")
                                .font(.subheadline)
                        } maximumValueLabel: {
                            Text("2h")
                                .font(.subheadline)
                        }
                        
                        Text("Automatically checks for IP changes at the specified interval")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                
                if preferences.scheduledIPCheckEnabled && !preferences.ipChangeNotificationEnabled {
                    Text("⚠️ Enable IP Change Notifications above to receive alerts when changes are detected")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .padding(.top, 4)
                }
            }
            
            Section("Manual IP Refresh") {
                HStack {
                    Button("Refresh IP Now") {
                        refreshIPManually()
                    }
                    .disabled(isRefreshing)
                    
                    if isRefreshing {
                        ProgressView()
                            .scaleEffect(0.5)
                            .frame(width: 20, height: 20)
                    }
                }
                
                if !currentIP.isEmpty {
                    HStack {
                        Text("Current IP:")
                        Spacer()
                        Text(currentIP)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                
                if let lastUpdated = lastUpdated {
                    HStack {
                        Text("Last Updated:")
                        Spacer()
                        Text(lastUpdated.formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            updateLocalState()
            updateCachedNetworkInterfaces()
        }
    }
    
    private func updateCachedNetworkInterfaces() {
        // Update cached interfaces from systemMonitor
        cachedNetworkInterfaces = systemMonitor.networkInterfaces
    }
    
    private func refreshNetworkInterfaces() {
        systemMonitor.refreshNetworkInterfaces()
        // Small delay to ensure systemMonitor has updated
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            updateCachedNetworkInterfaces()
        }
    }
    
    private func updateLocalState() {
        let manager = ExternalIPManager.shared
        currentIP = manager.externalIP
        lastUpdated = manager.lastUpdated
        isRefreshing = manager.isLoading
    }
    
    private func refreshIPManually() {
        isRefreshing = true
        
        ExternalIPManager.shared.refreshExternalIP()
        
        // Update state after a brief delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            updateLocalState()
        }
        
        // Stop loading indicator after reasonable timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            isRefreshing = false
            updateLocalState()
        }
    }
    
    private func formatTimeInterval(_ interval: Double) -> String {
        let minutes = Int(interval) / 60
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        
        if hours > 0 {
            if remainingMinutes > 0 {
                return "\(hours)h \(remainingMinutes)m"
            } else {
                return "\(hours)h"
            }
        } else {
            return "\(minutes)m"
        }
    }
    
    private func formatNotificationInterval(_ interval: Double) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        
        if minutes > 0 {
            if seconds > 0 {
                return "\(minutes)m \(seconds)s"
            } else {
                return "\(minutes)m"
            }
        } else {
            return "\(seconds)s"
        }
    }
}

struct NotificationSettingsView: View {
    @EnvironmentObject var preferences: PreferencesManager
    @Binding var isTestingEmail: Bool
    @Binding var testResultMessage: String
    @Binding var testResultColor: Color
    
    var body: some View {
        Form {
            Section(header: Text("Mailjet Email Notifications")) {
                Toggle("Enable Email Notifications", isOn: $preferences.mailjetEmailEnabled)
                
                if preferences.mailjetEmailEnabled {
                    TextField("Mailjet API Key", text: $preferences.mailjetAPIKey)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.username)
                        .disableAutocorrection(true)
                    
                    SecureField("Mailjet API Secret", text: $preferences.mailjetAPISecret)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.password)
                    
                    TextField("From Email Address", text: $preferences.mailjetFromEmail)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.emailAddress)
                        .disableAutocorrection(true)
                    
                    TextField("From Display Name", text: $preferences.mailjetFromName)
                        .textFieldStyle(.roundedBorder)
                        .disableAutocorrection(true)
                    
                    TextField("To Email Address", text: $preferences.mailjetToEmail)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.emailAddress)
                        .disableAutocorrection(true)
                    
                    HStack {
                        Button("Send Test Email") {
                            sendTestEmail()
                        }
                        .disabled(isTestingEmail || 
                                 preferences.mailjetAPIKey.isEmpty || 
                                 preferences.mailjetAPISecret.isEmpty || 
                                 preferences.mailjetFromEmail.isEmpty)
                        
                        if isTestingEmail {
                            ProgressView()
                                .scaleEffect(0.5)
                                .frame(width: 20, height: 20)
                        }
                    }
                    .padding(.top, 4)
                    
                    if !testResultMessage.isEmpty {
                        Text(testResultMessage)
                            .font(.subheadline)
                            .foregroundStyle(testResultColor)
                            .padding(.top, 2)
                    }
                    
                    if !preferences.mailjetToEmail.isEmpty {
                        Text("Notifications will be sent to: \(preferences.mailjetToEmail)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
            }
            
            Section(header: Text("UPS Power Change Notifications")) {
                Toggle("Notify on UPS Power Changes", isOn: $preferences.upsPowerChangeNotificationEnabled)
                
                if preferences.upsPowerChangeNotificationEnabled && preferences.mailjetEmailEnabled {
                    Text("You will receive email notifications when your UPS switches between AC power and battery power.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if preferences.upsPowerChangeNotificationEnabled && !preferences.mailjetEmailEnabled {
                    Text("Please enable and configure Mailjet email notifications above to receive UPS power change alerts.")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
            
            Section(header: Text("Bluetooth Low Battery Notifications")) {
                Toggle("Notify on Low Peripheral Battery", isOn: $preferences.bluetoothLowBatteryNotificationEnabled)

                if preferences.bluetoothLowBatteryNotificationEnabled {
                    HStack {
                        Text("Alert Threshold")
                        Spacer()
                        Text("\(Int(preferences.bluetoothLowBatteryThreshold))%")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $preferences.bluetoothLowBatteryThreshold, in: 5...50, step: 5)

                    if preferences.mailjetEmailEnabled {
                        Text("You will receive an email when a connected Bluetooth keyboard, mouse, trackpad, or other peripheral drops below this battery level.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Please enable and configure Mailjet email notifications above to receive low battery alerts.")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section(header: Text("IP Change Notifications")) {
                Toggle("Notify on IP Changes", isOn: $preferences.ipChangeNotificationEnabled)
                
                if preferences.ipChangeNotificationEnabled && preferences.mailjetEmailEnabled {
                    Text("You will receive email notifications when your external IP address changes.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if preferences.ipChangeNotificationEnabled && !preferences.mailjetEmailEnabled {
                    Text("Please enable and configure Mailjet email notifications above to receive IP change alerts.")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
    }
    
    private func sendTestEmail() {
        isTestingEmail = true
        testResultMessage = ""
        
        // Use the "To" email if specified, otherwise use the "From" email
        let toEmail = preferences.mailjetToEmail.isEmpty ? preferences.mailjetFromEmail : preferences.mailjetToEmail
        
        EmailService.shared.sendTestEmail(
            apiKey: preferences.mailjetAPIKey,
            apiSecret: preferences.mailjetAPISecret,
            fromEmail: preferences.mailjetFromEmail,
            fromName: preferences.mailjetFromName.isEmpty ? "Mac Stats" : preferences.mailjetFromName,
            toEmail: toEmail
        ) { result in
            DispatchQueue.main.async {
                isTestingEmail = false
                
                switch result {
                case .success(let message):
                    testResultMessage = message
                    testResultColor = .green
                case .failure(let error):
                    testResultMessage = error.localizedDescription
                    testResultColor = .red
                }
            }
        }
    }
}

/// Sets, changes or removes the Remote Macs passcode. Once set it can't be shown
/// again, because only a key made from it is kept.
private struct RemoteMacsPasscodeRow: View {
    @State private var entry = ""
    /// A passcode made here, shown until it has been copied to the other Macs:
    /// only a key derived from it is kept, so it can't be shown again later.
    @State private var generated: String?
    @State private var isEditing = false
    @State private var isSaving = false
    @State private var failed = false

    private var passcode: PeerPasscode { PeerPasscode.shared }

    var body: some View {
        LabeledContent {
            HStack {
                if let generated {
                    Text(generated)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .fixedSize()
                    Button("Copy") { copy(generated) }
                    if passcode.isSet && !isEditing {
                        Button("Done") { self.generated = nil }
                    } else {
                        Button("Set") { save(generated) }.disabled(isSaving)
                        Button("Cancel", action: cancel)
                    }
                } else if passcode.isSet && !isEditing {
                    Text("On").foregroundStyle(.secondary)
                    Button("Change…") { isEditing = true }
                    Button("Remove", action: remove)
                } else {
                    SecureField("Passcode", text: $entry, prompt: Text("\(PeerPasscode.minimumLength) or more characters"))
                        .labelsHidden()
                        .frame(width: 170)
                        .onSubmit { save(entry) }
                    Button("Set") { save(entry) }
                        .disabled(!PeerPasscode.isStrong(entry) || isSaving)
                    if entry.isEmpty {
                        Button("Generate") { generated = PeerPasscode.generate() }
                    }
                    if passcode.isMissing { Button("Remove", action: remove) }
                    if isEditing { Button("Cancel", action: cancel) }
                }
            }
        } label: {
            Text("Passcode")
            if failed {
                Text("The passcode couldn’t be saved in the Keychain.").foregroundStyle(.red)
            } else if generated != nil {
                Text("Save it in your password manager, then set the same one on each Mac. It isn’t shown again.")
            } else if passcode.isMissing {
                Text("The saved passcode couldn’t be read, so nothing is shared. Type it again, or remove it.").foregroundStyle(.red)
            } else {
                Text(passcode.isSet
                     ? "Macs with this passcode can see each other’s stats, encrypted on the way. Other Macs are listed without theirs."
                     : "Without one, any device on this Mac’s network can read its stats. Generate one here, then set the same one on each Mac.")
            }
        }
        #if DEBUG
        .onAppear {
            if DebugSnapshots.isActive && CommandLine.arguments.contains("--passcode-generate") {
                generated = PeerPasscode.generate()
            }
        }
        #endif
    }

    private func copy(_ passcode: String) {
        let item = NSPasteboardItem()
        item.setString(passcode, forType: .string)
        // Asks clipboard history apps not to keep it.
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([item])
    }

    private func cancel() {
        entry = ""
        generated = nil
        isEditing = false
        failed = false
    }

    private func remove() {
        passcode.remove()
        failed = false
        PeerStatsService.shared.browser.passcodeDidChange()
    }

    private func save(_ chosen: String) {
        guard PeerPasscode.isStrong(chosen), !isSaving else { return }
        isSaving = true
        Task {
            failed = !(await passcode.set(chosen))
            isSaving = false
            if !failed {
                entry = ""
                isEditing = false
                PeerStatsService.shared.browser.passcodeDidChange()
            }
        }
    }
}
