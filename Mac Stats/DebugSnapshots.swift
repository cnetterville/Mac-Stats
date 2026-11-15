//
//  DebugSnapshots.swift
//  Mac Stats
//
//  Debug builds only. Launching with `--snapshots <directory>` renders the
//  dropdown tabs, the Settings tabs, and the main window to PNG files with live
//  data and then quits, so layout changes can be checked without clicking
//  through the app (or when working on this Mac remotely).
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

    static var isActive: Bool { outputDirectory != nil }

    private static var started = false

    static func runIfRequested(monitor: SystemMonitor, preferences: PreferencesManager, history: StatsHistoryLogger) {
        guard let directory = outputDirectory, !started else { return }
        started = true
        monitor.viewerDidAppear()
        let wifi = WiFiManager()

        Task { @MainActor in
            // Let a few refreshes land so values and trend lines have data.
            try? await Task.sleep(for: .seconds(14))
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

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
                    for tab in MenuBarDropdownView.MonitorTab.allCases where tab != .battery || monitor.batteryInfo.present {
                        // The dropdown restores its tab from this key when it is created.
                        UserDefaults.standard.set(tab.rawValue, forKey: "lastMenuTab")
                        // Only the Overview is needed in both navigation styles.
                        if style == .topTabs && tab != .overview { continue }
                        await render(environment(MenuBarDropdownView()), size: nil, scheme: scheme, settle: 2.5,
                                     to: directory.appendingPathComponent("dropdown-\(style.name.lowercased().replacingOccurrences(of: " ", with: ""))-\(tab.rawValue.lowercased())-\(suffix).png"))
                    }
                }
                let settingsSize = CGSize(width: 520, height: 600)
                await render(environment(GeneralSettingsView(statsHistory: history)), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-general-\(suffix).png"))
                await render(environment(MenuBarSettingsView()), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-menubar-\(suffix).png"))
                await render(environment(DropdownSettingsView()), size: settingsSize, scheme: scheme,
                             to: directory.appendingPathComponent("settings-dropdown-\(suffix).png"))
            }
            await render(environment(TabbedStatsView().environmentObject(MenuBarImageManager())),
                         size: CGSize(width: 1000, height: 760), scheme: .dark, settle: 3,
                         to: directory.appendingPathComponent("main-window-dark.png"))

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
