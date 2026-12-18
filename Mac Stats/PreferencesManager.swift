//
//  PreferencesManager.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI
import Foundation
import ServiceManagement
import Combine

enum NetworkUnit: Int, CaseIterable {
    case bytes = 0
    case bits = 1
}

enum NetworkMonitoringMode: Int, CaseIterable {
    case interface = 0
    case process = 1
    
    var name: String {
        switch self {
        case .interface: return "Interface-based"
        case .process: return "Process-based"
        }
    }
    
    var description: String {
        switch self {
        case .interface: return "Monitor total traffic by network interface (en0, Wi-Fi, etc.)"
        case .process: return "Monitor network usage by application/process"
        }
    }
}

enum TemperatureUnit: Int, CaseIterable {
    case celsius = 0
    case fahrenheit = 1
    
    var symbol: String {
        switch self {
        case .celsius: return "°C"
        case .fahrenheit: return "°F"
        }
    }
    
    var name: String {
        switch self {
        case .celsius: return "Celsius"
        case .fahrenheit: return "Fahrenheit"
        }
    }
}

enum MenuBarChartStyle: Int, CaseIterable {
    case line = 0
    case bars = 1
    case ring = 2

    var name: String {
        switch self {
        case .line: return "Line"
        case .bars: return "Bars"
        case .ring: return "Ring"
        }
    }
}

/// How the dropdown switches between sections: icon tabs across the top, or a
/// labeled rail down the left side with the window/quit actions at its bottom.
enum DropdownNavigationStyle: Int, CaseIterable {
    case topTabs = 0
    case sidebar = 1

    var name: String {
        switch self {
        case .topTabs: return "Top Tabs"
        case .sidebar: return "Sidebar"
        }
    }
}

/// How much of the menu bar item is used: every enabled stat, one stat at a
/// time on a timer, or a single status-tinted gauge icon.
enum MenuBarDisplayMode: Int, CaseIterable {
    case all = 0
    case rotating = 1
    case compact = 2

    var name: String {
        switch self {
        case .all: return "All Stats"
        case .rotating: return "Rotate"
        case .compact: return "Icon Only"
        }
    }
}

/// Whether each menu bar stat is captioned with text ("CPU") or an SF Symbol.
enum MenuBarLabelStyle: Int, CaseIterable {
    case text = 0
    case symbols = 1

    var name: String {
        switch self {
        case .text: return "Text"
        case .symbols: return "Symbols"
        }
    }
}

/// Colouring for menu bar values and charts.
enum MenuBarColorMode: Int, CaseIterable {
    /// Neutral, turning yellow/red as a stat crosses its thresholds.
    case status = 0
    /// Status-coloured values, charts drawn in the system accent colour.
    case accent = 1
    /// Everything in the menu bar's own text colour, like system icons.
    case monochrome = 2

    var name: String {
        switch self {
        case .status: return "Status"
        case .accent: return "Accent"
        case .monochrome: return "Monochrome"
        }
    }
}

/// The metric tiles on the dropdown's Overview tab.
enum OverviewTileID: String, CaseIterable, Identifiable, Codable {
    case cpu, memory, disk, network, power, battery, cpuTemp, fan, uptime
    var id: String { rawValue }

    /// Download and Upload used to be separate tiles; saved layouts that name
    /// either one map onto the combined Network tile.
    init?(savedValue: String) {
        switch savedValue {
        case "download", "upload": self = .network
        default: self.init(rawValue: savedValue)
        }
    }

    var label: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .disk: return "Disk"
        case .network: return "Network"
        case .power: return "Power"
        case .battery: return "Battery"
        case .cpuTemp: return "CPU Temp"
        case .fan: return "Fan Speed"
        case .uptime: return "Uptime"
        }
    }

    var icon: String {
        switch self {
        case .cpu: return "cpu.fill"
        case .memory: return "memorychip.fill"
        case .disk: return "internaldrive.fill"
        case .network: return "arrow.up.arrow.down"
        case .power: return "bolt.fill"
        case .battery: return "battery.100"
        case .cpuTemp: return "thermometer.medium"
        case .fan: return "fanblades.fill"
        case .uptime: return "clock"
        }
    }

    static let defaultEnabled: [OverviewTileID] = [.cpu, .memory, .disk, .network, .power, .battery]
}

enum MenuBarStatID: String, CaseIterable, Identifiable, Codable {
    case cpu, memory, disk, network, uptime, power, cpuTemp, fanSpeed, battery, wifi, remoteMac
    var id: String { rawValue }
    var label: String {
        switch self {
        case .cpu: return "CPU Usage"
        case .memory: return "Memory"
        case .disk: return "Disk"
        case .network: return "Network"
        case .uptime: return "Uptime"
        case .power: return "Power"
        case .cpuTemp: return "CPU Temp"
        case .fanSpeed: return "Fan Speed"
        case .battery: return "Battery / Power"
        case .wifi: return "Wi-Fi"
        case .remoteMac: return "Remote Macs"
        }
    }
    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .disk: return "internaldrive"
        case .network: return "network"
        case .uptime: return "clock"
        case .power: return "bolt.fill"
        case .cpuTemp: return "thermometer"
        case .fanSpeed: return "fan"
        case .battery: return "battery.75"
        case .wifi: return "wifi"
        case .remoteMac: return "desktopcomputer"
        }
    }
}

class PreferencesManager: ObservableObject {
    // MARK: - Keys for UserDefaults
    private enum Keys: String {
        case showMenuBarCPU = "showMenuBarCPU"
        case showMenuBarMemory = "showMenuBarMemory"
        case showMenuBarDisk = "showMenuBarDisk"
        case showMenuBarNetwork = "showMenuBarNetwork"
        case showMenuBarUptime = "showMenuBarUptime"
        case showMenuBarPower = "showMenuBarPower"
        case showMenuBarCPUTemp = "showMenuBarCPUTemp"
        case showMenuBarFanSpeed = "showMenuBarFanSpeed"
        case showMenuBarBattery = "showMenuBarBattery"
        case showMenuBarWiFi = "showMenuBarWiFi"
        case showMenuBarRemoteMac = "showMenuBarRemoteMac"
        case menuBarRemoteMacName = "menuBarRemoteMacName"
        case remoteMacAddresses = "remoteMacAddresses"
        case shareStatsOnNetwork = "shareStatsOnNetwork"
        case showMenuBarCPUChart = "showMenuBarCPUChart"
        case showMenuBarMemChart = "showMenuBarMemChart"
        case showMenuBarPowerChart = "showMenuBarPowerChart"
        case showMenuBarTempChart = "showMenuBarTempChart"
        case showMenuBarFanChart = "showMenuBarFanChart"
        case showMenuBarDiskChart = "showMenuBarDiskChart"
        case showMenuBarNetworkChart = "showMenuBarNetworkChart"
        case menuBarMemoryByPressure = "menuBarMemoryByPressure"
        case menuBarOnlyWhenHigh = "menuBarOnlyWhenHigh"
        case menuBarChartStyle = "menuBarChartStyle"
        case menuBarDisplayMode = "menuBarDisplayMode"
        case menuBarLabelStyle = "menuBarLabelStyle"
        case menuBarColorMode = "menuBarColorMode"
        case menuBarRotationInterval = "menuBarRotationInterval"
        case dropdownNavigationStyle = "dropdownNavigationStyle"
        case overviewTileOrder = "overviewTileOrder"
        case overviewEnabledTiles = "overviewEnabledTiles"
        case showOverviewTimeMachine = "showOverviewTimeMachine"
        case showOverviewTopProcesses = "showOverviewTopProcesses"
        case showOverviewSystem = "showOverviewSystem"
        case updateInterval = "updateInterval"
        case powerUpdateInterval = "powerUpdateInterval"
        case launchAtStartup = "launchAtStartup"
        case selectedNetworkInterface = "selectedNetworkInterface"
        case networkUnit = "networkUnit"
        case networkMonitoringMode = "networkMonitoringMode"
        case autoScaleNetwork = "autoScaleNetwork"
        case temperatureUnit = "temperatureUnit"
        case menuBarStatOrder = "menuBarStatOrder"
        case statThresholds = "statThresholds"
        // Mailjet settings
        case mailjetEmailEnabled = "mailjetEmailEnabled"
        case mailjetFromEmail = "mailjetFromEmail"
        case mailjetFromName = "mailjetFromName"
        case mailjetToEmail = "mailjetToEmail"
        // UPS and IP notification settings
        case upsPowerChangeNotificationEnabled = "upsPowerChangeNotificationEnabled"
        case bluetoothLowBatteryNotificationEnabled = "bluetoothLowBatteryNotificationEnabled"
        case bluetoothLowBatteryThreshold = "bluetoothLowBatteryThreshold"
        case ipChangeNotificationEnabled = "ipChangeNotificationEnabled"
        case ipChangeNotificationInterval = "ipChangeNotificationInterval"
        // Scheduled IP checking
        case scheduledIPCheckEnabled = "scheduledIPCheckEnabled"
        case scheduledIPCheckInterval = "scheduledIPCheckInterval"
    }
    
    // MARK: - Published Properties
    @Published var showMenuBarCPU: Bool = true
    @Published var showMenuBarMemory: Bool = true
    @Published var showMenuBarDisk: Bool = false
    @Published var showMenuBarNetwork: Bool = false
    @Published var showMenuBarUptime: Bool = false
    @Published var showMenuBarPower: Bool = false
    @Published var showMenuBarCPUTemp: Bool = false
    @Published var showMenuBarFanSpeed: Bool = false
    @Published var showMenuBarBattery: Bool = false
    @Published var showMenuBarWiFi: Bool = false
    @Published var showMenuBarRemoteMac: Bool = false
    /// The remote Mac the menu bar item shows; empty for a count of all of them.
    @Published var menuBarRemoteMacName: String = ""
    /// Addresses of Macs Bonjour can't find (another network, a VPN), comma-separated.
    @Published var remoteMacAddresses: String = ""
    /// Offer this Mac's readings to other Macs running Mac Stats on the local network.
    @Published var shareStatsOnNetwork: Bool = true
    @Published var showMenuBarCPUChart: Bool = false
    @Published var showMenuBarMemChart: Bool = false
    @Published var showMenuBarPowerChart: Bool = false
    @Published var showMenuBarTempChart: Bool = false
    @Published var showMenuBarFanChart: Bool = false
    @Published var showMenuBarDiskChart: Bool = false
    @Published var showMenuBarNetworkChart: Bool = false
    /// Colour the menu bar memory stat by memory pressure instead of percent used.
    @Published var menuBarMemoryByPressure: Bool = false
    /// Stats that stay out of the menu bar until they reach their warning level.
    @Published var menuBarOnlyWhenHigh: Set<MenuBarStatID> = []
    @Published var menuBarChartStyle: MenuBarChartStyle = .bars
    @Published var menuBarDisplayMode: MenuBarDisplayMode = .all
    @Published var menuBarLabelStyle: MenuBarLabelStyle = .text
    @Published var menuBarColorMode: MenuBarColorMode = .status
    @Published var menuBarRotationInterval: TimeInterval = 5.0
    @Published var dropdownNavigationStyle: DropdownNavigationStyle = .sidebar
    // Dropdown Overview tab layout
    @Published var overviewTileOrder: [OverviewTileID] = OverviewTileID.allCases
    @Published var overviewEnabledTiles: Set<OverviewTileID> = Set(OverviewTileID.defaultEnabled)
    @Published var showOverviewTimeMachine: Bool = true
    @Published var showOverviewTopProcesses: Bool = true
    @Published var showOverviewSystem: Bool = true
    @Published var updateInterval: TimeInterval = 3.0  // Increased from 2 to 3 seconds for menubar app
    @Published var powerUpdateInterval: TimeInterval = 60.0  // Increased from 30 to 60 seconds - reduces macmon calls
    @Published var launchAtStartup: Bool = false
    @Published var selectedNetworkInterface: String = "All"
    @Published var networkUnit: NetworkUnit = .bytes
    @Published var networkMonitoringMode: NetworkMonitoringMode = .interface
    @Published var autoScaleNetwork: Bool = true
    @Published var temperatureUnit: TemperatureUnit = .celsius
    @Published var menuBarStatOrder: [MenuBarStatID] = MenuBarStatID.allCases
    /// Where CPU, memory, and disk readings turn to their warning and critical colours.
    @Published var thresholds = StatThresholds.default {
        didSet { StatColorScale.thresholds = thresholds }
    }
    
    // Mailjet Email Notification Settings
    @Published var mailjetEmailEnabled: Bool = false
    @Published var mailjetAPIKey: String = ""
    @Published var mailjetAPISecret: String = ""
    @Published var mailjetFromEmail: String = ""
    @Published var mailjetFromName: String = ""
    @Published var mailjetToEmail: String = ""
    
    // UPS Power Change Notification Settings
    @Published var upsPowerChangeNotificationEnabled: Bool = true

    // Bluetooth Peripheral Low Battery Notification Settings
    @Published var bluetoothLowBatteryNotificationEnabled: Bool = true
    @Published var bluetoothLowBatteryThreshold: Double = 20.0
    
    // IP Change Notification Settings
    @Published var ipChangeNotificationEnabled: Bool = false
    @Published var ipChangeNotificationInterval: Double = 300.0  // 5 minutes default
    
    // Scheduled IP Check Settings
    @Published var scheduledIPCheckEnabled: Bool = false
    @Published var scheduledIPCheckInterval: Double = 1800.0  // 30 minutes default
    
    // MARK: - Private Properties
    private var cancellables = Set<AnyCancellable>()
    private weak var systemMonitor: SystemMonitor?
    
    func setSystemMonitor(_ monitor: SystemMonitor) {
        self.systemMonitor = monitor
    }
    
    init() {
        loadUserDefaults()
        
        #if DEBUG
        let isSnapshotRun = CommandLine.arguments.contains("--snapshots")
        #else
        let isSnapshotRun = false
        #endif

        if isSnapshotRun {
            // A snapshot run (see DebugSnapshots) only draws the UI: it never sends
            // mail, touches the Keychain, or registers itself as a login item.
            mailjetEmailEnabled = false
            launchAtStartup = false
        } else {
            // Retrieve credentials from Keychain
            mailjetAPIKey = KeychainHelper.load(key: "mailjetAPIKey") ?? ""
            mailjetAPISecret = KeychainHelper.load(key: "mailjetAPISecret") ?? ""
        }
        
        // Setup observers for automatic saving
        setupChangeObservers()
    }
    
    // MARK: - Menu bar stat helpers

    /// The on/off preference behind each menu bar stat.
    func menuBarEnabledKeyPath(_ stat: MenuBarStatID) -> ReferenceWritableKeyPath<PreferencesManager, Bool> {
        switch stat {
        case .cpu:      return \.showMenuBarCPU
        case .memory:   return \.showMenuBarMemory
        case .disk:     return \.showMenuBarDisk
        case .network:  return \.showMenuBarNetwork
        case .uptime:   return \.showMenuBarUptime
        case .power:    return \.showMenuBarPower
        case .cpuTemp:  return \.showMenuBarCPUTemp
        case .fanSpeed: return \.showMenuBarFanSpeed
        case .battery:  return \.showMenuBarBattery
        case .wifi:     return \.showMenuBarWiFi
        case .remoteMac: return \.showMenuBarRemoteMac
        }
    }

    /// The mini-chart preference for stats that can draw one; nil for the rest.
    func menuBarChartKeyPath(_ stat: MenuBarStatID) -> ReferenceWritableKeyPath<PreferencesManager, Bool>? {
        switch stat {
        case .cpu:      return \.showMenuBarCPUChart
        case .memory:   return \.showMenuBarMemChart
        case .power:    return \.showMenuBarPowerChart
        case .cpuTemp:  return \.showMenuBarTempChart
        case .fanSpeed: return \.showMenuBarFanChart
        case .disk:     return \.showMenuBarDiskChart
        case .network:  return \.showMenuBarNetworkChart
        case .uptime, .battery, .wifi, .remoteMac: return nil
        }
    }

    /// Whether a stat has a warning level it can wait for before appearing.
    /// Fan speed has none of its own, so it follows CPU temperature.
    static func supportsOnlyWhenHigh(_ stat: MenuBarStatID) -> Bool {
        switch stat {
        case .cpu, .memory, .disk, .power, .cpuTemp, .fanSpeed: return true
        case .network, .uptime, .battery, .wifi, .remoteMac: return false
        }
    }

    private func updateLaunchAtStartupSetting() {
        if #available(macOS 13.0, *) {
            if launchAtStartup {
                do {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } catch {
                    print("Failed to register for launch at startup: \(error)")
                }
            } else {
                do {
                    if SMAppService.mainApp.status == .enabled {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    print("Failed to unregister for launch at startup: \(error)")
                }
            }
        }
    }
    
    func savePreferences() {
        saveUserDefaults()
    }
    
    private func saveUserDefaults() {
        UserDefaults.standard.set(showMenuBarCPU, forKey: Keys.showMenuBarCPU.rawValue)
        UserDefaults.standard.set(showMenuBarMemory, forKey: Keys.showMenuBarMemory.rawValue)
        UserDefaults.standard.set(showMenuBarDisk, forKey: Keys.showMenuBarDisk.rawValue)
        UserDefaults.standard.set(showMenuBarNetwork, forKey: Keys.showMenuBarNetwork.rawValue)
        UserDefaults.standard.set(showMenuBarUptime, forKey: Keys.showMenuBarUptime.rawValue)
        UserDefaults.standard.set(showMenuBarPower, forKey: Keys.showMenuBarPower.rawValue)
        UserDefaults.standard.set(showMenuBarCPUTemp, forKey: Keys.showMenuBarCPUTemp.rawValue)
        UserDefaults.standard.set(showMenuBarFanSpeed, forKey: Keys.showMenuBarFanSpeed.rawValue)
        UserDefaults.standard.set(showMenuBarBattery, forKey: Keys.showMenuBarBattery.rawValue)
        UserDefaults.standard.set(showMenuBarWiFi, forKey: Keys.showMenuBarWiFi.rawValue)
        UserDefaults.standard.set(showMenuBarRemoteMac, forKey: Keys.showMenuBarRemoteMac.rawValue)
        UserDefaults.standard.set(menuBarRemoteMacName, forKey: Keys.menuBarRemoteMacName.rawValue)
        UserDefaults.standard.set(remoteMacAddresses, forKey: Keys.remoteMacAddresses.rawValue)
        UserDefaults.standard.set(shareStatsOnNetwork, forKey: Keys.shareStatsOnNetwork.rawValue)
        UserDefaults.standard.set(showMenuBarCPUChart, forKey: Keys.showMenuBarCPUChart.rawValue)
        UserDefaults.standard.set(showMenuBarMemChart, forKey: Keys.showMenuBarMemChart.rawValue)
        UserDefaults.standard.set(showMenuBarPowerChart, forKey: Keys.showMenuBarPowerChart.rawValue)
        UserDefaults.standard.set(showMenuBarTempChart, forKey: Keys.showMenuBarTempChart.rawValue)
        UserDefaults.standard.set(showMenuBarFanChart, forKey: Keys.showMenuBarFanChart.rawValue)
        UserDefaults.standard.set(showMenuBarDiskChart, forKey: Keys.showMenuBarDiskChart.rawValue)
        UserDefaults.standard.set(showMenuBarNetworkChart, forKey: Keys.showMenuBarNetworkChart.rawValue)
        UserDefaults.standard.set(menuBarMemoryByPressure, forKey: Keys.menuBarMemoryByPressure.rawValue)
        UserDefaults.standard.set(menuBarOnlyWhenHigh.map(\.rawValue), forKey: Keys.menuBarOnlyWhenHigh.rawValue)
        UserDefaults.standard.set(menuBarChartStyle.rawValue, forKey: Keys.menuBarChartStyle.rawValue)
        UserDefaults.standard.set(menuBarDisplayMode.rawValue, forKey: Keys.menuBarDisplayMode.rawValue)
        UserDefaults.standard.set(menuBarLabelStyle.rawValue, forKey: Keys.menuBarLabelStyle.rawValue)
        UserDefaults.standard.set(menuBarColorMode.rawValue, forKey: Keys.menuBarColorMode.rawValue)
        UserDefaults.standard.set(menuBarRotationInterval, forKey: Keys.menuBarRotationInterval.rawValue)
        UserDefaults.standard.set(dropdownNavigationStyle.rawValue, forKey: Keys.dropdownNavigationStyle.rawValue)
        if let data = try? JSONEncoder().encode(overviewTileOrder) {
            UserDefaults.standard.set(data, forKey: Keys.overviewTileOrder.rawValue)
        }
        UserDefaults.standard.set(overviewEnabledTiles.map(\.rawValue), forKey: Keys.overviewEnabledTiles.rawValue)
        UserDefaults.standard.set(showOverviewTimeMachine, forKey: Keys.showOverviewTimeMachine.rawValue)
        UserDefaults.standard.set(showOverviewTopProcesses, forKey: Keys.showOverviewTopProcesses.rawValue)
        UserDefaults.standard.set(showOverviewSystem, forKey: Keys.showOverviewSystem.rawValue)
        UserDefaults.standard.set(updateInterval, forKey: Keys.updateInterval.rawValue)
        UserDefaults.standard.set(powerUpdateInterval, forKey: Keys.powerUpdateInterval.rawValue)
        UserDefaults.standard.set(launchAtStartup, forKey: Keys.launchAtStartup.rawValue)
        UserDefaults.standard.set(selectedNetworkInterface, forKey: Keys.selectedNetworkInterface.rawValue)
        UserDefaults.standard.set(networkUnit.rawValue, forKey: Keys.networkUnit.rawValue)
        UserDefaults.standard.set(networkMonitoringMode.rawValue, forKey: Keys.networkMonitoringMode.rawValue)
        UserDefaults.standard.set(autoScaleNetwork, forKey: Keys.autoScaleNetwork.rawValue)
        UserDefaults.standard.set(temperatureUnit.rawValue, forKey: Keys.temperatureUnit.rawValue)
        if let data = try? JSONEncoder().encode(menuBarStatOrder) {
            UserDefaults.standard.set(data, forKey: Keys.menuBarStatOrder.rawValue)
        }
        if let data = try? JSONEncoder().encode(thresholds) {
            UserDefaults.standard.set(data, forKey: Keys.statThresholds.rawValue)
        }
        
        // Mailjet email notification settings
        UserDefaults.standard.set(mailjetEmailEnabled, forKey: Keys.mailjetEmailEnabled.rawValue)
        UserDefaults.standard.set(mailjetFromEmail, forKey: Keys.mailjetFromEmail.rawValue)
        UserDefaults.standard.set(mailjetFromName, forKey: Keys.mailjetFromName.rawValue)
        UserDefaults.standard.set(mailjetToEmail, forKey: Keys.mailjetToEmail.rawValue)
        
        // UPS and IP notification settings
        UserDefaults.standard.set(upsPowerChangeNotificationEnabled, forKey: Keys.upsPowerChangeNotificationEnabled.rawValue)
        UserDefaults.standard.set(bluetoothLowBatteryNotificationEnabled, forKey: Keys.bluetoothLowBatteryNotificationEnabled.rawValue)
        UserDefaults.standard.set(bluetoothLowBatteryThreshold, forKey: Keys.bluetoothLowBatteryThreshold.rawValue)
        UserDefaults.standard.set(ipChangeNotificationEnabled, forKey: Keys.ipChangeNotificationEnabled.rawValue)
        UserDefaults.standard.set(ipChangeNotificationInterval, forKey: Keys.ipChangeNotificationInterval.rawValue)
        
        // Scheduled IP check settings
        UserDefaults.standard.set(scheduledIPCheckEnabled, forKey: Keys.scheduledIPCheckEnabled.rawValue)
        UserDefaults.standard.set(scheduledIPCheckInterval, forKey: Keys.scheduledIPCheckInterval.rawValue)
        
        updateLaunchAtStartupSetting()
        
        // Store credentials in Keychain
        if !mailjetAPIKey.isEmpty {
            KeychainHelper.save(key: "mailjetAPIKey", value: mailjetAPIKey)
        }
        
        if !mailjetAPISecret.isEmpty {
            KeychainHelper.save(key: "mailjetAPISecret", value: mailjetAPISecret)
        }
    }
    
    private func loadUserDefaults() {
        showMenuBarCPU = UserDefaults.standard.object(forKey: Keys.showMenuBarCPU.rawValue) as? Bool ?? true
        showMenuBarMemory = UserDefaults.standard.object(forKey: Keys.showMenuBarMemory.rawValue) as? Bool ?? true
        showMenuBarDisk = UserDefaults.standard.object(forKey: Keys.showMenuBarDisk.rawValue) as? Bool ?? false
        showMenuBarNetwork = UserDefaults.standard.object(forKey: Keys.showMenuBarNetwork.rawValue) as? Bool ?? false
        showMenuBarUptime = UserDefaults.standard.object(forKey: Keys.showMenuBarUptime.rawValue) as? Bool ?? false
        showMenuBarPower = UserDefaults.standard.object(forKey: Keys.showMenuBarPower.rawValue) as? Bool ?? false
        showMenuBarCPUTemp = UserDefaults.standard.object(forKey: Keys.showMenuBarCPUTemp.rawValue) as? Bool ?? false
        showMenuBarFanSpeed = UserDefaults.standard.object(forKey: Keys.showMenuBarFanSpeed.rawValue) as? Bool ?? false
        showMenuBarBattery = UserDefaults.standard.object(forKey: Keys.showMenuBarBattery.rawValue) as? Bool ?? false
        showMenuBarWiFi = UserDefaults.standard.object(forKey: Keys.showMenuBarWiFi.rawValue) as? Bool ?? false
        showMenuBarRemoteMac = UserDefaults.standard.object(forKey: Keys.showMenuBarRemoteMac.rawValue) as? Bool ?? false
        menuBarRemoteMacName = UserDefaults.standard.string(forKey: Keys.menuBarRemoteMacName.rawValue) ?? ""
        remoteMacAddresses = UserDefaults.standard.string(forKey: Keys.remoteMacAddresses.rawValue) ?? ""
        shareStatsOnNetwork = UserDefaults.standard.object(forKey: Keys.shareStatsOnNetwork.rawValue) as? Bool ?? true
        showMenuBarCPUChart = UserDefaults.standard.object(forKey: Keys.showMenuBarCPUChart.rawValue) as? Bool ?? false
        showMenuBarMemChart = UserDefaults.standard.object(forKey: Keys.showMenuBarMemChart.rawValue) as? Bool ?? false
        showMenuBarPowerChart = UserDefaults.standard.object(forKey: Keys.showMenuBarPowerChart.rawValue) as? Bool ?? false
        showMenuBarTempChart = UserDefaults.standard.object(forKey: Keys.showMenuBarTempChart.rawValue) as? Bool ?? false
        showMenuBarFanChart = UserDefaults.standard.object(forKey: Keys.showMenuBarFanChart.rawValue) as? Bool ?? false
        showMenuBarDiskChart = UserDefaults.standard.bool(forKey: Keys.showMenuBarDiskChart.rawValue)
        showMenuBarNetworkChart = UserDefaults.standard.bool(forKey: Keys.showMenuBarNetworkChart.rawValue)
        menuBarMemoryByPressure = UserDefaults.standard.bool(forKey: Keys.menuBarMemoryByPressure.rawValue)
        if let raw = UserDefaults.standard.stringArray(forKey: Keys.menuBarOnlyWhenHigh.rawValue) {
            menuBarOnlyWhenHigh = Set(raw.compactMap(MenuBarStatID.init(rawValue:)))
        }
        menuBarChartStyle = (UserDefaults.standard.object(forKey: Keys.menuBarChartStyle.rawValue) as? Int).flatMap(MenuBarChartStyle.init(rawValue:)) ?? .bars
        menuBarDisplayMode = MenuBarDisplayMode(rawValue: UserDefaults.standard.integer(forKey: Keys.menuBarDisplayMode.rawValue)) ?? .all
        menuBarLabelStyle = MenuBarLabelStyle(rawValue: UserDefaults.standard.integer(forKey: Keys.menuBarLabelStyle.rawValue)) ?? .text
        menuBarColorMode = MenuBarColorMode(rawValue: UserDefaults.standard.integer(forKey: Keys.menuBarColorMode.rawValue)) ?? .status
        menuBarRotationInterval = UserDefaults.standard.double(forKey: Keys.menuBarRotationInterval.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.menuBarRotationInterval.rawValue) : 5.0
        dropdownNavigationStyle = (UserDefaults.standard.object(forKey: Keys.dropdownNavigationStyle.rawValue) as? Int).flatMap(DropdownNavigationStyle.init(rawValue:)) ?? .sidebar
        // Decoded as plain strings so a layout saved before Download/Upload were
        // merged still loads instead of failing on the retired names.
        if let data = UserDefaults.standard.data(forKey: Keys.overviewTileOrder.rawValue),
           let saved = try? JSONDecoder().decode([String].self, from: data) {
            var order: [OverviewTileID] = []
            for tile in saved.compactMap(OverviewTileID.init(savedValue:)) where !order.contains(tile) {
                order.append(tile)
            }
            for tile in OverviewTileID.allCases where !order.contains(tile) { order.append(tile) }
            overviewTileOrder = order
        }
        if let raw = UserDefaults.standard.stringArray(forKey: Keys.overviewEnabledTiles.rawValue) {
            overviewEnabledTiles = Set(raw.compactMap(OverviewTileID.init(savedValue:)))
        }
        showOverviewTimeMachine = UserDefaults.standard.object(forKey: Keys.showOverviewTimeMachine.rawValue) as? Bool ?? true
        showOverviewTopProcesses = UserDefaults.standard.object(forKey: Keys.showOverviewTopProcesses.rawValue) as? Bool ?? true
        showOverviewSystem = UserDefaults.standard.object(forKey: Keys.showOverviewSystem.rawValue) as? Bool ?? true
        updateInterval = UserDefaults.standard.double(forKey: Keys.updateInterval.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.updateInterval.rawValue) : 3.0  // Default 3 seconds
        powerUpdateInterval = UserDefaults.standard.double(forKey: Keys.powerUpdateInterval.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.powerUpdateInterval.rawValue) : 60.0  // Default 60 seconds
        launchAtStartup = UserDefaults.standard.bool(forKey: Keys.launchAtStartup.rawValue)
        selectedNetworkInterface = UserDefaults.standard.string(forKey: Keys.selectedNetworkInterface.rawValue) ?? "All"
        networkUnit = NetworkUnit(rawValue: UserDefaults.standard.integer(forKey: Keys.networkUnit.rawValue)) ?? .bytes
        networkMonitoringMode = NetworkMonitoringMode(rawValue: UserDefaults.standard.integer(forKey: Keys.networkMonitoringMode.rawValue)) ?? .interface
        autoScaleNetwork = UserDefaults.standard.object(forKey: Keys.autoScaleNetwork.rawValue) as? Bool ?? true
        temperatureUnit = TemperatureUnit(rawValue: UserDefaults.standard.integer(forKey: Keys.temperatureUnit.rawValue)) ?? .celsius
        if let data = UserDefaults.standard.data(forKey: Keys.menuBarStatOrder.rawValue),
           var order = try? JSONDecoder().decode([MenuBarStatID].self, from: data) {
            // Append any newly added stats missing from the saved order
            for stat in MenuBarStatID.allCases where !order.contains(stat) { order.append(stat) }
            menuBarStatOrder = order
        }
        if let data = UserDefaults.standard.data(forKey: Keys.statThresholds.rawValue),
           let saved = try? JSONDecoder().decode(StatThresholds.self, from: data) {
            thresholds = saved
        }
        StatColorScale.thresholds = thresholds
        
        // Mailjet email notification settings
        mailjetEmailEnabled = UserDefaults.standard.bool(forKey: Keys.mailjetEmailEnabled.rawValue)
        mailjetFromEmail = UserDefaults.standard.string(forKey: Keys.mailjetFromEmail.rawValue) ?? ""
        mailjetFromName = UserDefaults.standard.string(forKey: Keys.mailjetFromName.rawValue) ?? ""
        mailjetToEmail = UserDefaults.standard.string(forKey: Keys.mailjetToEmail.rawValue) ?? ""
        
        // UPS and IP notification settings
        upsPowerChangeNotificationEnabled = UserDefaults.standard.object(forKey: Keys.upsPowerChangeNotificationEnabled.rawValue) as? Bool ?? true
        bluetoothLowBatteryNotificationEnabled = UserDefaults.standard.object(forKey: Keys.bluetoothLowBatteryNotificationEnabled.rawValue) as? Bool ?? true
        bluetoothLowBatteryThreshold = UserDefaults.standard.double(forKey: Keys.bluetoothLowBatteryThreshold.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.bluetoothLowBatteryThreshold.rawValue) : 20.0
        ipChangeNotificationEnabled = UserDefaults.standard.bool(forKey: Keys.ipChangeNotificationEnabled.rawValue)
        ipChangeNotificationInterval = UserDefaults.standard.double(forKey: Keys.ipChangeNotificationInterval.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.ipChangeNotificationInterval.rawValue) : 300.0
        
        // Scheduled IP check settings
        scheduledIPCheckEnabled = UserDefaults.standard.bool(forKey: Keys.scheduledIPCheckEnabled.rawValue)
        scheduledIPCheckInterval = UserDefaults.standard.double(forKey: Keys.scheduledIPCheckInterval.rawValue) != 0 ? UserDefaults.standard.double(forKey: Keys.scheduledIPCheckInterval.rawValue) : 1800.0
    }
    
    private func setupChangeObservers() {
        // Debounce all changes to reduce the frequency of saves
        // This prevents excessive UserDefaults writes when rapidly changing settings
        
        // Group 2: Menu bar preferences
        let menuBarPublishers = Publishers.MergeMany([
            $showMenuBarCPU.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarMemory.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarDisk.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarNetwork.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarUptime.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarPower.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarCPUTemp.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarFanSpeed.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarBattery.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarWiFi.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarRemoteMac.map { _ in () }.eraseToAnyPublisher(),
            $menuBarRemoteMacName.map { _ in () }.eraseToAnyPublisher(),
            $remoteMacAddresses.map { _ in () }.eraseToAnyPublisher(),
            $shareStatsOnNetwork.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarCPUChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarMemChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarPowerChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarTempChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarFanChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarDiskChart.map { _ in () }.eraseToAnyPublisher(),
            $showMenuBarNetworkChart.map { _ in () }.eraseToAnyPublisher(),
            $menuBarMemoryByPressure.map { _ in () }.eraseToAnyPublisher(),
            $menuBarOnlyWhenHigh.map { _ in () }.eraseToAnyPublisher(),
            $menuBarChartStyle.map { _ in () }.eraseToAnyPublisher(),
            $menuBarDisplayMode.map { _ in () }.eraseToAnyPublisher(),
            $menuBarLabelStyle.map { _ in () }.eraseToAnyPublisher(),
            $menuBarColorMode.map { _ in () }.eraseToAnyPublisher(),
            $menuBarRotationInterval.map { _ in () }.eraseToAnyPublisher()
        ])

        // Dropdown Overview layout
        let overviewPublishers = Publishers.MergeMany([
            $dropdownNavigationStyle.map { _ in () }.eraseToAnyPublisher(),
            $overviewTileOrder.map { _ in () }.eraseToAnyPublisher(),
            $overviewEnabledTiles.map { _ in () }.eraseToAnyPublisher(),
            $showOverviewTimeMachine.map { _ in () }.eraseToAnyPublisher(),
            $showOverviewTopProcesses.map { _ in () }.eraseToAnyPublisher(),
            $showOverviewSystem.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Group 3: Update intervals and startup
        let systemPublishers = Publishers.MergeMany([
            $updateInterval.map { _ in () }.eraseToAnyPublisher(),
            $powerUpdateInterval.map { _ in () }.eraseToAnyPublisher(),
            $launchAtStartup.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Group 4: Network preferences
        let networkPublishers = Publishers.MergeMany([
            $selectedNetworkInterface.map { _ in () }.eraseToAnyPublisher(),
            $networkUnit.map { _ in () }.eraseToAnyPublisher(),
            $networkMonitoringMode.map { _ in () }.eraseToAnyPublisher(),
            $autoScaleNetwork.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Group 5: Temperature and UI preferences
        let uiPublishers = Publishers.MergeMany([
            $temperatureUnit.map { _ in () }.eraseToAnyPublisher(),
            $menuBarStatOrder.map { _ in () }.eraseToAnyPublisher(),
            $thresholds.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Group 6: Email notification settings
        let emailPublishers = Publishers.MergeMany([
            $mailjetEmailEnabled.map { _ in () }.eraseToAnyPublisher(),
            $mailjetAPIKey.map { _ in () }.eraseToAnyPublisher(),
            $mailjetAPISecret.map { _ in () }.eraseToAnyPublisher(),
            $mailjetFromEmail.map { _ in () }.eraseToAnyPublisher(),
            $mailjetFromName.map { _ in () }.eraseToAnyPublisher(),
            $mailjetToEmail.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Group 7: Notification preferences
        let notificationPublishers = Publishers.MergeMany([
            $upsPowerChangeNotificationEnabled.map { _ in () }.eraseToAnyPublisher(),
            $bluetoothLowBatteryNotificationEnabled.map { _ in () }.eraseToAnyPublisher(),
            $bluetoothLowBatteryThreshold.map { _ in () }.eraseToAnyPublisher(),
            $ipChangeNotificationEnabled.map { _ in () }.eraseToAnyPublisher(),
            $ipChangeNotificationInterval.map { _ in () }.eraseToAnyPublisher(),
            $scheduledIPCheckEnabled.map { _ in () }.eraseToAnyPublisher(),
            $scheduledIPCheckInterval.map { _ in () }.eraseToAnyPublisher()
        ])
        
        // Combine all groups
        Publishers.MergeMany([
            menuBarPublishers.eraseToAnyPublisher(),
            overviewPublishers.eraseToAnyPublisher(),
            systemPublishers.eraseToAnyPublisher(),
            networkPublishers.eraseToAnyPublisher(),
            uiPublishers.eraseToAnyPublisher(),
            emailPublishers.eraseToAnyPublisher(),
            notificationPublishers.eraseToAnyPublisher()
        ])
        .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
        .sink { [weak self] (_: Void) -> Void in
            self?.saveUserDefaults()
        }
        .store(in: &cancellables)
        
        // Separate observers for update intervals that need to update SystemMonitor
        $updateInterval
            .dropFirst() // Ignore initial value
            .removeDuplicates()
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.systemMonitor?.updateMonitoringInterval(newValue)
            }
            .store(in: &cancellables)
        
        $powerUpdateInterval
            .dropFirst() // Ignore initial value
            .removeDuplicates()
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] newValue in
                self?.systemMonitor?.updatePowerMonitoringInterval(newValue)
            }
            .store(in: &cancellables)
    }
}