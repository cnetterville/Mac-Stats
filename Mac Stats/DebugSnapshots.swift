//
//  DebugSnapshots.swift
//  Mac Stats
//
//  Debug builds only. Launching with `--snapshots <directory>` renders the
//  dropdown tabs and the Settings tabs to PNG files with live data and then
//  quits, so layout changes can be checked without clicking through the app
//  (or when working on this Mac remotely). `--sections cpu,remote` renders only
//  those sidebar sections.
//

#if DEBUG
import SwiftUI
import AppKit

@MainActor
enum DebugSnapshots {
    /// The directory passed after `--snapshots`, if any.
    static let outputDirectory: URL? = {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--snapshots"), index + 1 < arguments.count else { return nil }
        return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
    }()

    /// The sidebar sections after `--sections`; nil renders everything.
    private static let onlySections: [String]? = {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--sections"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1].split(separator: ",").map(String.init)
    }()

    static var isActive: Bool { outputDirectory != nil }
    /// Set while the Remote Macs section is rendered with a Mac's details open.
    static var showsRemoteMacDetail = false
    /// Set while a sidebar section is rendered with its second list open.
    static var showsSidebarExtras = false

    private static var started = false

    static func runIfRequested(monitor: SystemMonitor, preferences: PreferencesManager, history: StatsHistoryLogger) {
        guard let directory = outputDirectory, !started else { return }
        started = true
        monitor.viewerDidAppear()
        let wifi = WiFiManager()
        // Share and browse as the app does, so Remote Macs has peers to show
        // (and this run's own readings can be fetched while it waits).
        // This Mac is listed too, so there is always one with every reading.
        PeerStatsService.shared.browser.includesSelf = true
        PeerStatsService.shared.start(monitor: monitor, preferences: preferences)
        PeerStatsService.shared.browser.beginWatching()

        Task { @MainActor in
            // Let a few refreshes land so values and trend lines have data.
            try? await Task.sleep(for: .seconds(onlySections == nil ? 14 : 8))
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            // A Mac without a battery can still check that section, with sample readings
            // put back as often as the monitor clears them.
            if onlySections?.contains("battery") == true && !monitor.batteryInfo.present {
                Task { @MainActor in
                    while true {
                        monitor.batteryInfo = BatteryInfo(name: "Sample", isCharging: false, isPluggedIn: false, chargeLevel: 34,
                                                          timeRemaining: 142, present: true, cycleCount: 212, health: "Good",
                                                          temperature: 31, amperage: -1450, voltage: 12_300, maxCapacity: 91)
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                }
                try? await Task.sleep(for: .milliseconds(200))
            }

            func environment(_ view: some View) -> AnyView {
                AnyView(view
                    .environment(monitor)
                    .environmentObject(preferences)
                    .environmentObject(ExternalIPManager.shared)
                    .environmentObject(wifi)
                    .environment(history))
            }

            for scheme in [ColorScheme.dark, .light] {
                let suffix = scheme == .dark ? "dark" : "light"
                for style in DropdownNavigationStyle.allCases {
                    preferences.dropdownNavigationStyle = style
                    for tab in MenuBarDropdownView.MonitorTab.allCases
                    where (tab != .battery || monitor.batteryInfo.present)
                        && (tab != .otherMacs || !PeerStatsService.shared.browser.peers.isEmpty) {
                        // `--sections toptabs` checks the other style, whose sections are separate views.
                        if style == .topTabs && onlySections?.contains("toptabs") == true {
                            UserDefaults.standard.set(tab.rawValue, forKey: "lastMenuTab")
                            await render(environment(MenuBarDropdownView()), size: nil, scheme: scheme, settle: 2.5,
                                         to: directory.appendingPathComponent("dropdown-toptabs-\(tab.rawValue.lowercased())-\(suffix).png"))
                            continue
                        }
                        if let onlySections, style != .sidebar || !onlySections.contains(where: tab.rawValue.lowercased().hasPrefix) { continue }
                        // The dropdown restores its tab from this key when it is created.
                        UserDefaults.standard.set(tab.rawValue, forKey: "lastMenuTab")
                        // Only the Overview is needed in both navigation styles.
                        if style == .topTabs && tab != .overview { continue }
                        // The sidebar style has no Overview: its rail shows the readings.
                        if style == .sidebar && tab == .overview { continue }
                        // The Network tab opens its Wi-Fi list, and a scan takes several seconds.
                        await render(environment(MenuBarDropdownView()), size: nil, scheme: scheme,
                                     settle: tab == .network ? 9 : tab == .power || tab == .cpu ? 6 : 2.5,
                                     to: directory.appendingPathComponent("dropdown-\(style.name.lowercased().replacingOccurrences(of: " ", with: ""))-\(tab.rawValue.lowercased())-\(suffix).png"))
                        if style == .sidebar && [.cpu, .network, .disk, .power].contains(tab) {
                            showsSidebarExtras = true
                            await render(environment(MenuBarDropdownView()), size: nil, scheme: scheme,
                                         settle: tab == .disk ? 4 : tab == .network ? 9 : 6,
                                         to: directory.appendingPathComponent("dropdown-sidebar-\(tab.rawValue.lowercased())-more-\(suffix).png"))
                            showsSidebarExtras = false
                        }
                        if style == .sidebar && tab == .otherMacs {
                            showsRemoteMacDetail = true
                            await render(environment(MenuBarDropdownView()), size: nil, scheme: scheme, settle: 2.5,
                                         to: directory.appendingPathComponent("dropdown-sidebar-remote mac detail-\(suffix).png"))
                            showsRemoteMacDetail = false
                        }
                    }
                }
                if onlySections?.contains("settings") == true {
                    await render(environment(GeneralSettingsView(statsHistory: history)), size: CGSize(width: 520, height: 600),
                                 scheme: scheme, to: directory.appendingPathComponent("settings-general-\(suffix).png"))
                }
                if onlySections != nil { continue }
                let settingsSize = CGSize(width: 520, height: 600)
                await render(environment(GeneralSettingsView(statsHistory: history)), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-general-\(suffix).png"))
                await render(environment(MenuBarSettingsView()), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-menubar-\(suffix).png"))
                await render(environment(DropdownSettingsView()), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-dropdown-\(suffix).png"))
                await render(environment(ThresholdSettingsView()), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-thresholds-\(suffix).png"))
            }
            if onlySections != nil {
                NSApp.terminate(nil)
                return
            }
            // The menu bar item with every stat and chart on, in each chart style,
            // then with every stat waiting for its warning level. These change
            // preferences, which is why snapshot runs use their own defaults domain.
            for stat in MenuBarStatID.allCases {
                preferences[keyPath: preferences.menuBarEnabledKeyPath(stat)] = true
                if let chart = preferences.menuBarChartKeyPath(stat) { preferences[keyPath: chart] = true }
            }
            preferences.menuBarDisplayMode = .all
            preferences.menuBarOnlyWhenHigh = []
            preferences.menuBarRemoteMacName = ""
            func menuBarItem(light: Bool) -> AnyView {
                environment(MenuBarIconView(isLightBar: light)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(light ? Color(white: 0.92) : Color(white: 0.1)))
            }
            for style in MenuBarChartStyle.allCases {
                preferences.menuBarChartStyle = style
                await render(menuBarItem(light: false), size: nil, scheme: .dark, settle: 0.5,
                             to: directory.appendingPathComponent("menubar-all-\(style.name.lowercased())-dark.png"))
            }
            await render(menuBarItem(light: true), size: nil, scheme: .light, settle: 0.5,
                         to: directory.appendingPathComponent("menubar-all-ring-light.png"))
            if let name = PeerStatsService.shared.browser.peers.first?.displayName {
                preferences.menuBarRemoteMacName = name
                await render(menuBarItem(light: false), size: nil, scheme: .dark, settle: 0.5,
                             to: directory.appendingPathComponent("menubar-one-remote-mac-dark.png"))
            }
            preferences.menuBarOnlyWhenHigh = Set(MenuBarStatID.allCases.filter(PreferencesManager.supportsOnlyWhenHigh))
            await render(menuBarItem(light: false), size: nil, scheme: .dark, settle: 0.5,
                         to: directory.appendingPathComponent("menubar-only-when-high-dark.png"))

            NSApp.terminate(nil)
        }
    }

    /// Hosts the view in an off-screen window, waits for it to settle, and writes a PNG.
    /// A nil size uses the view's own fitting size.
    private static func render(_ view: AnyView, size: CGSize?, scheme: ColorScheme, settle: Double = 1.5, to url: URL) async {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        // Materials and glass don't draw off screen, so give the view a solid backdrop.
        let hosting = NSHostingView(rootView: view
            .background(scheme == .dark ? Color(white: 0.13) : Color(white: 0.94))
            .environment(\.colorScheme, scheme))
        hosting.appearance = appearance

        let window = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: size?.width ?? 500, height: size?.height ?? 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.backgroundColor = .windowBackgroundColor
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()

        try? await Task.sleep(for: .seconds(settle))
        hosting.layoutSubtreeIfNeeded()
        let fitting = size ?? hosting.fittingSize
        window.setContentSize(fitting)
        hosting.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .seconds(0.5))

        if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: url)
            }
        }
        window.close()
    }
}
#endif
