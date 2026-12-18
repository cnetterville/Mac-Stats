//
//  WiFiManager.swift
//  Mac Stats
//
//  Created by Mac Stats on Current Date
//

import Foundation
import CoreWLAN
import Network
import SystemConfiguration
import CoreLocation

// MARK: - WiFi Info Structure
struct WiFiInfo {
    let isConnected: Bool
    let networkName: String
    let signalStrength: Int // RSSI in dBm
    let securityType: String
    let hasPermission: Bool
    let errorMessage: String?
    let isWiFiEnabled: Bool
    let linkQuality: Double // 0.0 to 1.0
    let hasLocationPermission: Bool
    let channel: Int        // WiFi channel number (0 = unknown)
    let band: String        // "2.4 GHz", "5 GHz", "6 GHz", or ""
    let linkSpeedMbps: Double // Current PHY transmit rate, in Mbps (0 = unknown)
    let wifiStandard: String  // "Wi-Fi 6", "Wi-Fi 6E", "Wi-Fi 7", "802.11ac", etc., or ""
    let channelWidth: String  // "20 MHz", "40 MHz", "80 MHz", "160 MHz", or ""
    let bssid: String         // Access point MAC address, or ""

    init(isConnected: Bool, networkName: String, signalStrength: Int, securityType: String,
         hasPermission: Bool, errorMessage: String?, isWiFiEnabled: Bool, linkQuality: Double,
         hasLocationPermission: Bool, channel: Int = 0, band: String = "", linkSpeedMbps: Double = 0.0,
         wifiStandard: String = "", channelWidth: String = "", bssid: String = "") {
        self.isConnected = isConnected
        self.networkName = networkName
        self.signalStrength = signalStrength
        self.securityType = securityType
        self.hasPermission = hasPermission
        self.errorMessage = errorMessage
        self.isWiFiEnabled = isWiFiEnabled
        self.linkQuality = linkQuality
        self.hasLocationPermission = hasLocationPermission
        self.channel = channel
        self.band = band
        self.linkSpeedMbps = linkSpeedMbps
        self.wifiStandard = wifiStandard
        self.channelWidth = channelWidth
        self.bssid = bssid
    }

    static let disconnected = WiFiInfo(
        isConnected: false,
        networkName: "",
        signalStrength: -100,
        securityType: "",
        hasPermission: true,
        errorMessage: nil,
        isWiFiEnabled: false,
        linkQuality: 0.0,
        hasLocationPermission: false
    )

    static let noPermission = WiFiInfo(
        isConnected: false,
        networkName: "",
        signalStrength: -100,
        securityType: "",
        hasPermission: false,
        errorMessage: "WiFi information requires additional permissions",
        isWiFiEnabled: false,
        linkQuality: 0.0,
        hasLocationPermission: false
    )
}

// MARK: - Wi-Fi link (menu bar)

/// The current Wi-Fi association, read straight from CoreWLAN. Cheap enough to
/// call on every menu bar redraw, which is what keeps the signal current there.
struct WiFiLink {
    var isPoweredOn: Bool
    /// Nil when not associated, or when Mac Stats lacks Location access.
    var ssid: String?
    /// dBm; 0 when not associated.
    var rssi: Int

    var isConnected: Bool { isPoweredOn && rssi != 0 }

    /// Signal from 0 (−90 dBm or weaker) to 1 (−50 dBm or stronger), for the bars symbol.
    var quality: Double { isConnected ? min(max(Double(rssi + 90) / 40, 0), 1) : 0 }

    static func current() -> WiFiLink {
        guard let interface = CWWiFiClient.shared().interface() else {
            return WiFiLink(isPoweredOn: false, ssid: nil, rssi: 0)
        }
        let powered = interface.powerOn()
        return WiFiLink(isPoweredOn: powered, ssid: powered ? interface.ssid() : nil,
                        rssi: powered ? interface.rssiValue() : 0)
    }
}

// MARK: - WiFi Manager
class WiFiManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var wifiInfo: WiFiInfo = .disconnected
    private var wifiClient: CWWiFiClient?
    private var networkMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "WiFiMonitor")
    private var locationManager: CLLocationManager?
    private var hasRequestedLocationPermission = false
    
    override init() {
        super.init()
        setupLocationManager()
        setupWiFiClient()
        setupNetworkMonitor()
        refreshWiFiInfo()
    }
    
    deinit {
        networkMonitor?.cancel()
    }
    
    private func setupLocationManager() {
        locationManager = CLLocationManager()
        locationManager?.delegate = self
        
        // Check current authorization status
        let authStatus = locationManager?.authorizationStatus ?? .notDetermined
        print("Current location authorization status: \(authStatus.rawValue)")
        
        if authStatus == .notDetermined && !hasRequestedLocationPermission {
            print("Requesting location permission for WiFi access...")
            locationManager?.requestAlwaysAuthorization()
            hasRequestedLocationPermission = true
        }
    }
    
    // MARK: - CLLocationManagerDelegate
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        print("Location authorization changed to: \(status.rawValue)")
        
        DispatchQueue.main.async {
            // Wait a moment for the permission to take effect, then refresh
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.refreshWiFiInfo()
            }
        }
    }
    
    private func setupWiFiClient() {
        wifiClient = CWWiFiClient.shared()
        print("WiFi client initialized successfully")
    }
    
    private func setupNetworkMonitor() {
        networkMonitor = NWPathMonitor(requiredInterfaceType: .wifi)
        networkMonitor?.pathUpdateHandler = { [weak self] path in
            print("Network path changed - WiFi available: \(path.usesInterfaceType(.wifi)), satisfied: \(path.status == .satisfied)")
            DispatchQueue.main.async {
                self?.refreshWiFiInfo()
            }
        }
        networkMonitor?.start(queue: monitorQueue)
    }
    
    func refreshWiFiInfo() {
        print("Refreshing WiFi info...")
        
        let hasLocationPermission = checkLocationPermission()
        print("Location permission status: \(hasLocationPermission)")
        
        guard let client = wifiClient else {
            print("No WiFi client available")
            DispatchQueue.main.async {
                self.wifiInfo = .noPermission
            }
            return
        }
        
        // Try to get all interfaces first
        let interfaces = client.interfaces()
        print("Found \(interfaces?.count ?? 0) WiFi interfaces")
        
        // Try to get the default interface
        guard let interface = client.interface() else {
            print("No default WiFi interface found, trying alternative methods...")
            
            // Try network path monitoring as fallback
            if let wifiStatus = getWiFiInfoFromNetworkPath() {
                DispatchQueue.main.async {
                    self.wifiInfo = wifiStatus
                }
                return
            }
            
            DispatchQueue.main.async {
                self.wifiInfo = WiFiInfo(
                    isConnected: false,
                    networkName: "",
                    signalStrength: -100,
                    securityType: "",
                    hasPermission: true,
                    errorMessage: "No WiFi interface found",
                    isWiFiEnabled: false,
                    linkQuality: 0.0,
                    hasLocationPermission: hasLocationPermission
                )
            }
            return
        }
        
        // Check if WiFi is powered on
        let isWiFiEnabled = interface.powerOn()
        print("WiFi enabled: \(isWiFiEnabled)")
        
        // Try to get SSID
        let ssid = interface.ssid()
        print("SSID from CoreWLAN: \(ssid ?? "nil")")
        
        // Check if we're actually connected using multiple methods
        var isConnected = false
        var networkName = ""
        var signalStrength = -100
        var securityType = ""
        
        var channel = 0
        var band = ""
        var linkSpeedMbps = 0.0
        var wifiStandard = ""
        var channelWidth = ""
        var bssid = ""

        if let ssidName = ssid, !ssidName.isEmpty {
            // We got SSID successfully
            isConnected = true
            networkName = ssidName
            signalStrength = interface.rssiValue()
            securityType = getSecurityType(from: interface)
            channel = interface.wlanChannel()?.channelNumber ?? 0
            band = getBandString(from: interface.wlanChannel()?.channelBand)
            linkSpeedMbps = interface.transmitRate()
            wifiStandard = getWiFiStandardString(mode: interface.activePHYMode(), band: band)
            channelWidth = getChannelWidthString(from: interface.wlanChannel()?.channelWidth)
            bssid = interface.bssid() ?? ""
            print("Successfully got WiFi details via CoreWLAN")
        } else if isWiFiEnabled {
            // WiFi is enabled but no SSID - might be permission issue or not connected
            print("WiFi is enabled but SSID is unavailable")
            
            // Check if network path monitoring indicates WiFi is active
            if let networkPathInfo = getWiFiInfoFromNetworkPath() {
                print("Network path method found WiFi connection")
                isConnected = networkPathInfo.isConnected
                networkName = networkPathInfo.networkName
                signalStrength = networkPathInfo.signalStrength
                securityType = networkPathInfo.securityType
            } else if isWiFiLikelyActive() {
                // Interface-based detection suggests WiFi is active
                print("Interface analysis suggests WiFi is active")
                isConnected = true
                networkName = hasLocationPermission ? "Connected Network" : "Connected (Name Hidden)"
                signalStrength = -55 // Reasonable estimate
                securityType = "Unknown"
            }
        }
        
        if isConnected && networkName.isEmpty {
            networkName = hasLocationPermission ? "Connected Network" : "Connected (Name Hidden)"
        }
        
        let quality = isConnected ? calculateLinkQuality(rssi: signalStrength) : 0.0
        
        DispatchQueue.main.async {
            self.wifiInfo = WiFiInfo(
                isConnected: isConnected,
                networkName: networkName,
                signalStrength: signalStrength,
                securityType: securityType,
                hasPermission: true,
                errorMessage: isConnected ? nil : (isWiFiEnabled ? "Not connected to any network" : "WiFi is disabled"),
                isWiFiEnabled: isWiFiEnabled,
                linkQuality: quality,
                hasLocationPermission: hasLocationPermission,
                channel: channel,
                band: band,
                linkSpeedMbps: linkSpeedMbps,
                wifiStandard: wifiStandard,
                channelWidth: channelWidth,
                bssid: bssid
            )
        }
        
        if isConnected {
            print("Successfully updated WiFi info - Connected to: \(networkName)")
        } else {
            print("WiFi is \(isWiFiEnabled ? "enabled but not connected" : "disabled")")
        }
    }
    
    private func checkLocationPermission() -> Bool {
        guard let manager = locationManager else { return false }
        let status = manager.authorizationStatus
        return status == .authorizedAlways
    }
    
    /// Detects WiFi state via NWPathMonitor when CoreWLAN can't provide details
    /// (no default interface, or SSID hidden by privacy restrictions). Blocks the
    /// calling thread for up to 2 seconds waiting for the first path update.
    private func getWiFiInfoFromNetworkPath() -> WiFiInfo? {
        let pathMonitor = NWPathMonitor(requiredInterfaceType: .wifi)
        let semaphore = DispatchSemaphore(value: 0)
        var result: WiFiInfo?

        pathMonitor.pathUpdateHandler = { path in
            print("Network path check - WiFi interface active: \(path.usesInterfaceType(.wifi)), status: \(path.status)")

            let hasLocationPermission = self.checkLocationPermission()
            if path.usesInterfaceType(.wifi) && path.status == .satisfied {
                print("Network path confirms active WiFi connection")
                result = WiFiInfo(
                    isConnected: true,
                    networkName: hasLocationPermission ? "WiFi Network (Details Limited)" : "WiFi Connected",
                    signalStrength: -50, // Estimate for active connection
                    securityType: "Unknown",
                    hasPermission: true,
                    errorMessage: nil,
                    isWiFiEnabled: true,
                    linkQuality: 0.7,
                    hasLocationPermission: hasLocationPermission
                )
            } else if path.usesInterfaceType(.wifi) {
                // WiFi interface exists but not connected
                result = WiFiInfo(
                    isConnected: false,
                    networkName: "",
                    signalStrength: -100,
                    securityType: "",
                    hasPermission: true,
                    errorMessage: "WiFi interface detected but connection unsatisfied",
                    isWiFiEnabled: true,
                    linkQuality: 0.0,
                    hasLocationPermission: hasLocationPermission
                )
            }

            semaphore.signal()
        }

        pathMonitor.start(queue: DispatchQueue.global())
        _ = semaphore.wait(timeout: .now() + 2.0) // Wait up to 2 seconds
        pathMonitor.cancel()

        return result
    }
    
    // Helper method to check active network interfaces
    private func getActiveNetworkInterfaces() -> [String] {
        var interfaces: [String] = []
        
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else {
            print("Failed to get network interfaces")
            return interfaces
        }
        
        defer { freeifaddrs(ifaddr) }
        
        var ptr = ifaddr
        while ptr != nil {
            let interface = ptr!.pointee
            let name = String(cString: interface.ifa_name)
            let flags = interface.ifa_flags
            
            // Check if interface is up and running
            if (flags & UInt32(IFF_UP)) != 0 && (flags & UInt32(IFF_RUNNING)) != 0 {
                interfaces.append(name)
                print("Active interface found: \(name)")
            }
            
            ptr = interface.ifa_next
        }
        
        return interfaces
    }
    
    // Helper method to check if WiFi is likely active based on interface names
    private func isWiFiLikelyActive() -> Bool {
        let activeInterfaces = getActiveNetworkInterfaces()
        
        // Look for typical WiFi interface names on macOS, prioritizing en2 as WiFi
        let wifiPatterns = ["en2", "en0", "en1"] // Prioritize en2 as WiFi interface
        
        for interface in activeInterfaces {
            // Check if this looks like a WiFi interface
            if wifiPatterns.contains(interface) {
                // Check en2 first as it's now assumed to be WiFi
                if interface == "en2" {
                    print("Interface \(interface) detected - likely WiFi (en2 is configured as WiFi)")
                    return true
                }
                // Fallback to en0/en1 if en2 is not available
                else if interface == "en0" || interface == "en1" {
                    print("Interface \(interface) detected - potential WiFi fallback")
                    return true
                }
            }
        }
        
        return false
    }
    
    private func calculateLinkQuality(rssi: Int) -> Double {
        // Convert RSSI to a quality percentage (0.0 to 1.0)
        // RSSI typically ranges from -30 (excellent) to -90 (poor)
        let normalizedRssi = max(-90, min(-30, rssi))
        return Double(normalizedRssi + 90) / 60.0
    }
    
    private func getWiFiStandardString(mode: CWPHYMode, band: String) -> String {
        switch mode {
        case .modeNone: return ""
        case .mode11a: return "802.11a"
        case .mode11b: return "802.11b"
        case .mode11g: return "802.11g"
        case .mode11n: return "Wi-Fi 4"
        case .mode11ac: return "Wi-Fi 5"
        case .mode11ax: return band == "6 GHz" ? "Wi-Fi 6E" : "Wi-Fi 6"
        case .mode11be: return "Wi-Fi 7"
        @unknown default:
            // A standard newer than anything named in this SDK — report the
            // newest one we know about rather than an empty string.
            return "Wi-Fi 7"
        }
    }

    private func getChannelWidthString(from width: CWChannelWidth?) -> String {
        guard let width else { return "" }
        switch width {
        case .widthUnknown: return ""
        case .width20MHz: return "20 MHz"
        case .width40MHz: return "40 MHz"
        case .width80MHz: return "80 MHz"
        case .width160MHz: return "160 MHz"
        @unknown default: return ""
        }
    }

    private func getBandString(from band: CWChannelBand?) -> String {
        guard let band else { return "" }
        switch band {
        case .bandUnknown: return ""
        case .band2GHz: return "2.4 GHz"
        case .band5GHz: return "5 GHz"
        case .band6GHz: return "6 GHz"
        @unknown default: return ""
        }
    }

    private func getSecurityType(from interface: CWInterface) -> String {
        let security = interface.security()
        
        switch security {
        case .none:
            return "Open"
        case .WEP:
            return "WEP"
        case .wpaPersonal:
            return "WPA Personal"
        case .wpaPersonalMixed:
            return "WPA/WPA2 Personal"
        case .wpa2Personal:
            return "WPA2 Personal"
        case .personal:
            return "WPA3 Personal"
        case .dynamicWEP:
            return "Dynamic WEP"
        case .wpaEnterprise:
            return "WPA Enterprise"
        case .wpaEnterpriseMixed:
            return "WPA/WPA2 Enterprise"
        case .wpa2Enterprise:
            return "WPA2 Enterprise"
        case .enterprise:
            return "WPA3 Enterprise"
        case .wpa3Transition:
            return "WPA3 Transition"
        case .OWE:
            return "OWE"
        case .oweTransition:
            return "OWE Transition"
        case .unknown:
            return "Unknown"
        case .wpa3Personal:
            return "WPA3 Personal"
        case .wpa3Enterprise:
            return "WPA3 Enterprise"
        @unknown default:
            return "Unknown"
        }
    }
    
    // Helper function to request location permission manually
    func requestLocationPermission() {
        guard let manager = locationManager else { return }
        
        if manager.authorizationStatus == .notDetermined {
            manager.requestAlwaysAuthorization()
        }
    }
    
    // Helper function to format the current link (transmit) speed, e.g. "866 Mbps" or "1.2 Gbps"
    func formattedLinkSpeed() -> String {
        let mbps = wifiInfo.linkSpeedMbps
        guard mbps > 0 else { return "" }
        if mbps >= 1000 {
            return String(format: "%.1f Gbps", mbps / 1000)
        }
        return String(format: "%.0f Mbps", mbps)
    }

    // Helper function to get signal strength as a percentage
    func getSignalStrengthPercentage() -> Int {
        // RSSI typically ranges from -30 (excellent) to -90 (poor)
        // Convert to 0-100 percentage
        let rssi = wifiInfo.signalStrength
        let percentage = max(0, min(100, (rssi + 90) * 100 / 60))
        return percentage
    }
    
    // Helper function to get signal strength description
    func getSignalStrengthDescription() -> String {
        let percentage = getSignalStrengthPercentage()
        switch percentage {
        case 80...100:
            return "Excellent"
        case 60...79:
            return "Good"
        case 40...59:
            return "Fair"
        case 20...39:
            return "Weak"
        default:
            return "Poor"
        }
    }
    
    // Helper function to get WiFi icon name
    func getWiFiIconName() -> String {
        if !wifiInfo.isWiFiEnabled {
            return "wifi.slash"
        }
        
        if !wifiInfo.isConnected {
            return "wifi.exclamationmark"
        }
        
        if !wifiInfo.hasLocationPermission {
            return "wifi.router"
        }
        
        let percentage = getSignalStrengthPercentage()
        switch percentage {
        case 75...100:
            return "wifi"
        case 50...74:
            return "wifi"
        case 25...49:
            return "wifi"
        default:
            return "wifi"
        }
    }
    
    // Helper function to get WiFi icon color
    func getWiFiIconColor() -> String {
        if !wifiInfo.isWiFiEnabled {
            return "secondary"
        }
        
        if !wifiInfo.isConnected {
            return "orange"
        }
        
        if !wifiInfo.hasLocationPermission {
            return "blue"
        }
        
        let percentage = getSignalStrengthPercentage()
        switch percentage {
        case 75...100:
            return "green"
        case 50...74:
            return "yellow"
        case 25...49:
            return "orange"
        default:
            return "red"
        }
    }
}