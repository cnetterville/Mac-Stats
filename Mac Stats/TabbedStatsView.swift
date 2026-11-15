import SwiftUI

// MARK: - External Drive Structure
private struct ExternalDrive: Equatable {
    let mountPoint: String
    let displayName: String
    let fileSystem: String
    let totalSpace: Double
    let freeSpace: Double
    let isRemovable: Bool
    let isEjectable: Bool
    let deviceName: String
    
    static func == (lhs: ExternalDrive, rhs: ExternalDrive) -> Bool {
        return lhs.mountPoint == rhs.mountPoint
    }
}

enum StatsCategory: String, CaseIterable {
    case overview = "Overview"
    case performance = "Performance" 
    case storage = "Storage"
    case network = "Network"
    case power = "Power"
    case system = "System"
    
    var icon: String {
        switch self {
        case .overview: return "chart.bar.fill"
        case .performance: return "speedometer"
        case .storage: return "internaldrive.fill"
        case .network: return "network"
        case .power: return "bolt.fill"
        case .system: return "info.circle.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .overview: return .blue
        case .performance: return .orange
        case .storage: return .purple
        case .network: return .green
        case .power: return .yellow
        case .system: return .gray
        }
    }
}

struct TabbedStatsView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    @EnvironmentObject var externalIPManager: ExternalIPManager
    @EnvironmentObject var imageManager: MenuBarImageManager
    @EnvironmentObject var wifiManager: WiFiManager
    @Environment(\.openSettings) private var openSettings
    @State private var selectedCategory: StatsCategory = .overview
    @State private var performanceExtras = PerformanceExtrasMonitor()
    @State private var storageExtras = StorageExtrasMonitor()
    @State private var systemDetails = SystemDetailsMonitor()
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            
            categoryPicker
            
            ScrollView {
                LazyVStack(spacing: 12) {
                    contentForCategory(selectedCategory)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
        }
        .frame(minWidth: 600, minHeight: 500)
        .liquidGlassWindow(material: LiquidGlassTheme.windowMaterial)
        .onAppear {
            print("TabbedStatsView appeared")
            if !systemMonitor.initialDataLoaded {
                print("Data not loaded, forcing refresh...")
                systemMonitor.refreshAllData()
            }
        }
    }
    
    private var headerView: some View {
        HStack {
            Text("Mac Stats")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Spacer()
            
            HStack(spacing: 8) {
                GlassButton(action: {
                    print("Refresh button pressed - forcing data refresh")
                    systemMonitor.refreshAllData()
                    externalIPManager.refreshExternalIP()
                    wifiManager.refreshWiFiInfo()
                }, material: .thin) {
                    Image(systemName: "arrow.clockwise")
                        .font(.title2)
                }
                .help("Refresh Data")
                
                GlassButton(action: {
                    openSettings()
                }, material: .thin) {
                    Text("Settings")
                }
            }
        }
        .toolbarStrip(material: LiquidGlassTheme.headerMaterial)
    }
    
    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(StatsCategory.allCases, id: \.self) { category in
                        glassCategoryButton(for: category)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background(LiquidGlassTheme.headerMaterial.flatMaterial)
    }

    @ViewBuilder
    private func categoryLabel(for category: StatsCategory, isSelected: Bool) -> some View {
        let label = HStack(spacing: 6) {
            Image(systemName: category.icon)
                .font(.subheadline)
            Text(category.rawValue)
                .font(.subheadline)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(isSelected ? Color.primary : Color.secondary)

        if isSelected {
            label.glassEffect(.regular.tint(category.color.opacity(0.3)).interactive(), in: Capsule())
        } else {
            label
        }
    }

    private func glassCategoryButton(for category: StatsCategory) -> some View {
        Button(action: {
            // Temporarily disable menu bar updates during tab transition to prevent SwiftUI warnings
            imageManager.temporarilyDisableUpdates()
            selectedCategory = category
        }) {
            categoryLabel(for: category, isSelected: selectedCategory == category)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func contentForCategory(_ category: StatsCategory) -> some View {
        switch category {
        case .overview:
            overviewContent
        case .performance:
            performanceContent
        case .storage:
            storageContent
        case .network:
            networkContent
        case .power:
            powerContent
        case .system:
            systemContent
        }
    }
    
    private var overviewContent: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                EnhancedCompactStatsCard(
                    title: "CPU Usage",
                    value: String(format: "%.1f%%", systemMonitor.cpuUsage),
                    icon: "cpu",
                    color: usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)),
                    subtitle: systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo
                )
                
                EnhancedCompactStatsCard(
                    title: "Memory Usage",
                    value: String(format: "%.1f%%", systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100),
                    icon: "memorychip",
                    color: memoryUsageColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100),
                    subtitle: String(format: "%.1f / %.1f GB", systemMonitor.memoryUsage.used, systemMonitor.memoryUsage.total)
                )
                
                EnhancedCompactStatsCard(
                    title: "Disk Usage",
                    value: String(format: "%.1f%%", ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100),
                    icon: "internaldrive",
                    color: .purple,
                    subtitle: String(format: "%.0f GB free", systemMonitor.diskUsage.free)
                )
            }
            
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                if wifiManager.wifiInfo.isConnected {
                    EnhancedCompactStatsCard(
                        title: "WiFi",
                        value: wifiManager.wifiInfo.networkName,
                        icon: "wifi",
                        color: .green,
                        subtitle: "\(wifiManager.wifiInfo.signalStrength) dBm"
                    )
                } else if !wifiManager.wifiInfo.hasPermission {
                    EnhancedCompactStatsCard(
                        title: "WiFi",
                        value: "Permission Required",
                        icon: "wifi.exclamationmark",
                        color: .orange,
                        subtitle: "Limited Access"
                    )
                } else {
                    EnhancedCompactStatsCard(
                        title: "WiFi",
                        value: "Disconnected",
                        icon: "wifi.slash",
                        color: .secondary,
                        subtitle: "Not Connected"
                    )
                }
                
                EnhancedCompactStatsCard(
                    title: "Upload",
                    value: "\(NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: preferences.networkUnit == .bits ? .bits : .bytes, autoScale: preferences.autoScaleNetwork).value) \(NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: preferences.networkUnit == .bits ? .bits : .bytes, autoScale: preferences.autoScaleNetwork).unit)",
                    icon: "arrow.up.circle",
                    color: .red,
                    subtitle: "Network"
                )
                
                EnhancedCompactStatsCard(
                    title: "Download",
                    value: "\(NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: preferences.networkUnit == .bits ? .bits : .bytes, autoScale: preferences.autoScaleNetwork).value) \(NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: preferences.networkUnit == .bits ? .bits : .bytes, autoScale: preferences.autoScaleNetwork).unit)",
                    icon: "arrow.down.circle",
                    color: .blue,
                    subtitle: "Network"
                )
            }
            
            systemOverviewCard
            
            if systemMonitor.batteryInfo.present {
                quickBatteryCard
            } else if systemMonitor.upsInfo.present && systemMonitor.upsInfo.name != "Power Device" {
                quickUPSCard
            }
        }
    }
    
    private var performanceContent: some View {
        VStack(spacing: 12) {
            fullCPUCard
            fullMemoryCard
            GPUUsageCard(extras: performanceExtras)
            CPUFrequencyCard(extras: performanceExtras)
            EnergyImpactCard(extras: performanceExtras)
        }
        .onAppear { performanceExtras.start() }
        .onDisappear { performanceExtras.stop() }
    }

    private var storageContent: some View {
        VStack(spacing: 12) {
            fullDiskCard
            externalDrivesCard
            SSDHealthCard(extras: storageExtras)
            TimeMachineCard(extras: storageExtras)
        }
        .onAppear { storageExtras.start() }
        .onDisappear { storageExtras.stop() }
    }
    
    private var fullDiskCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Disk Usage", icon: "internaldrive", color: .purple)
			
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Used Space")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.0f GB / %.0f GB", systemMonitor.diskUsage.total - (systemMonitor.diskUsage.free - systemMonitor.diskUsage.purgeable), systemMonitor.diskUsage.total))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.purple)
                        }
						
                        ProgressView(value: systemMonitor.diskUsage.total - (systemMonitor.diskUsage.free - systemMonitor.diskUsage.purgeable), total: systemMonitor.diskUsage.total)
                            .tint(.purple)
                            .scaleEffect(y: 1.5)
                    }
					
                    VStack(alignment: .leading, spacing: 6) {
                        let totalSpace = systemMonitor.diskUsage.total
                        let usedSpace = totalSpace - systemMonitor.diskUsage.free
                        let purgeableSpace = systemMonitor.diskUsage.purgeable
                        let freeSpace = systemMonitor.diskUsage.free - purgeableSpace

                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 8, height: 8)
                                Text("Free")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.0f GB", freeSpace))
                                .font(.subheadline)
                                .monospacedDigit()
                                .foregroundStyle(.green)
                        }

                        if purgeableSpace > 0.1 {
                            HStack {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(Color.gray.opacity(0.7))
                                        .frame(width: 8, height: 8)
                                    Text("Purgeable")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.0f GB", purgeableSpace))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
					
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.purple)
                                    .frame(width: 8, height: 8)
                                Text("Used")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f%% (%.0f GB)", (usedSpace / totalSpace) * 100, usedSpace))
                                .font(.subheadline)
                                .monospacedDigit()
                                .foregroundStyle(.purple)
                        }

                        if systemMonitor.diskReadRate > 0 || systemMonitor.diskWriteRate > 0 {
                            Divider()
                            HStack {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(.mint).font(.subheadline)
                                    Text("Read").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.1f MB/s", systemMonitor.diskReadRate)).font(.subheadline).monospacedDigit().foregroundStyle(.mint)
                            }
                            HStack {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.circle.fill").foregroundStyle(.orange).font(.subheadline)
                                    Text("Write").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.1f MB/s", systemMonitor.diskWriteRate)).font(.subheadline).monospacedDigit().foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var externalDrivesCard: some View {
        let drives = getExternalDrives()
        
        return EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "External Drives", icon: "externaldrive.fill", color: .purple)
			
                if !drives.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(drives, id: \.mountPoint) { drive in
                            externalDriveRow(drive: drive)
                        }
                    }
                } else {
                    HStack {
                        Image(systemName: "externaldrive")
                            .foregroundStyle(.secondary)
                            .font(.title2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("No External Drives")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text("Connect external drives to see them here")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }
        }
    }
    
    private var networkContent: some View {
        VStack(spacing: 12) {
            fullNetworkCard
            
            wifiCard
            
            networkInterfacesCard
            
            if !externalIPManager.externalIP.isEmpty {
                externalIPCard
            }
        }
    }
    
    private var fullNetworkCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Network Activity", icon: "network", color: .green)
			
                VStack(alignment: .leading, spacing: 8) {
                    let unitType: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
                    let uploadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                    let downloadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "arrow.up.circle.fill")
                                    .foregroundStyle(.red)
                                    .font(.subheadline)
                                Text("Upload")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
							
                            HStack {
                                Text("\(uploadFormatted.value) \(uploadFormatted.unit)")
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.red)
								
                                Spacer()
                                
                                if !systemMonitor.uploadHistory.isEmpty {
                                    SparklineView(
                                        data: systemMonitor.uploadHistory.map { $0 / 1000 },
                                        lineColor: .red,
                                        lineWidth: 1.5
                                    )
                                    .frame(width: 60, height: 25)
                                }
                            }
                        }
                        
                        Divider()
                            .frame(height: 50)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(.blue)
                                    .font(.subheadline)
                                Text("Download")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
							
                            HStack {
                                Text("\(downloadFormatted.value) \(downloadFormatted.unit)")
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.blue)
								
                                Spacer()
                                
                                if !systemMonitor.downloadHistory.isEmpty {
                                    SparklineView(
                                        data: systemMonitor.downloadHistory.map { $0 / 1000 },
                                        lineColor: .blue,
                                        lineWidth: 1.5
                                    )
                                    .frame(width: 60, height: 25)
                                }
                            }
                        }
                    }
					
                    if !systemMonitor.uploadHistory.isEmpty || !systemMonitor.downloadHistory.isEmpty {
                        Divider()
						
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Peak Speeds")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            // Removed the second part of this code, leaving only the variable declaration in this context.
                            }
                            
                            Spacer()
                            
                            VStack(alignment: .trailing, spacing: 1) {
                                if let maxUpload = systemMonitor.uploadHistory.max() {
                                    let maxUploadFormatted = NetworkFormatter.formatNetworkValue(maxUpload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                    Text("↑ \(maxUploadFormatted.value) \(maxUploadFormatted.unit)")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(.red)
                                }
                            
                                if let maxDownload = systemMonitor.downloadHistory.max() {
                                    let maxDownloadFormatted = NetworkFormatter.formatNetworkValue(maxDownload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                    Text("↓ \(maxDownloadFormatted.value) \(maxDownloadFormatted.unit)")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(.blue)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var powerContent: some View {
        VStack(spacing: 12) {
            // Always show power consumption when on the Power tab — don't require the preference flag
            fullPowerConsumptionCard

            // Temperature and cooling are thermally inseparable from power
            temperatureCard

            if systemMonitor.batteryInfo.present {
                fullBatteryCard
            }

            if systemMonitor.upsInfo.present {
                fullUPSCard
            }
        }
    }
    
    private var systemContent: some View {
        VStack(spacing: 12) {
            fullSystemInfoCard
            displaysCard
            temperatureCard
            systemResourcesCard
        }
        .onAppear { systemDetails.start() }
        .onDisappear { systemDetails.stop() }
    }

    private var displaysCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Displays", icon: "display", color: .blue)

                if !systemDetails.displays.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(systemDetails.displays) { display in
                            HStack {
                                Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                                    .foregroundStyle(.blue)
                                    .font(.subheadline)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(display.name)
                                            .font(.subheadline)
                                            .fontWeight(.medium)
                                        if display.isMain {
                                            Text("Main")
                                                .font(.subheadline)
                                                .foregroundStyle(.blue)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(
                                                    Capsule().fill(Color.blue.opacity(0.15))
                                                )
                                        }
                                    }
                                    Text("\(display.widthPx) × \(display.heightPx) @ \(Int(display.refreshRateHz.rounded()))Hz")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                } else {
                    Text(systemDetails.hasSampled ? "No displays detected" : "Loading...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
            }
        }
    }
    
    private var wifiCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(
                    title: "WiFi Status", 
                    icon: wifiManager.getWiFiIconName(), 
                    color: getWiFiCardColor()
                )
				
                VStack(alignment: .leading, spacing: 8) {
                    if wifiManager.wifiInfo.isConnected {
                        HStack {
                            Text("Network Name")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(wifiManager.wifiInfo.networkName)
                                .font(.title3)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                        }
                        
                        Divider()
						
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Signal Strength")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                HStack(spacing: 4) {
                                    Text("\(wifiManager.wifiInfo.signalStrength) dBm")
                                        .font(.subheadline)
                                        .fontWeight(.semibold)
                                        .monospacedDigit()
                                        .foregroundStyle(getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength))
                                    
                                    Text("(\(wifiManager.getSignalStrengthPercentage())%)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Quality: \(wifiManager.getSignalStrengthDescription())")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    
                                    HStack(spacing: 2) {
                                        ForEach(0..<4) { index in
                                            Rectangle()
                                                .fill(index < getSignalBars(for: wifiManager.getSignalStrengthPercentage()) ? 
                                                     getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength) : 
                                                     Color.secondary.opacity(0.3))
                                                .frame(width: 4, height: CGFloat(6 + index * 2))
                                        }
                                    }
                                }
                                
                                ProgressView(value: Double(wifiManager.getSignalStrengthPercentage()), total: 100)
                                    .tint(getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength))
                                    .scaleEffect(y: 1.2)
                            }
                        }
                        
                        Divider()
						
                        GlassInfoRowView(label: "Security", value: wifiManager.wifiInfo.securityType, 
                                       valueColor: getSecurityColor(for: wifiManager.wifiInfo.securityType))

                        if wifiManager.wifiInfo.linkSpeedMbps > 0 {
                            GlassInfoRowView(label: "Speed", value: wifiManager.formattedLinkSpeed())
                        }
                        if !wifiManager.wifiInfo.wifiStandard.isEmpty {
                            GlassInfoRowView(label: "Standard", value: wifiManager.wifiInfo.wifiStandard)
                        }
                        if !wifiManager.wifiInfo.channelWidth.isEmpty {
                            GlassInfoRowView(label: "Channel Width", value: wifiManager.wifiInfo.channelWidth)
                        }
                        if !wifiManager.wifiInfo.bssid.isEmpty {
                            GlassInfoRowView(label: "Access Point", value: wifiManager.wifiInfo.bssid)
                        }
                        
                    } else if !wifiManager.wifiInfo.hasPermission {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Permission Required")
                                        .font(.subheadline)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.orange)
                                    Text("Additional Access Needed")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            
                            Text("WiFi information requires additional system permissions to access detailed network information. This is normal behavior on macOS for privacy protection.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            
                            if let errorMessage = wifiManager.wifiInfo.errorMessage {
                                Text("Technical details: \(errorMessage)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .italic()
                            }
                        }
                        
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: "wifi.slash")
                                    .foregroundStyle(.secondary)
                                    .font(.title2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("WiFi Disconnected")
                                        .font(.subheadline)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.secondary)
                                    Text("No Active Connection")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            
                            Text("Connect to a WiFi network to see detailed connection information, signal strength, and security details.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
					
                    Divider()
					
                    HStack {
                        Button(action: {
                            wifiManager.refreshWiFiInfo()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline)
                                Text("Refresh WiFi Info")
                                    .font(.subheadline)
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.blue)
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("Access: \(wifiManager.wifiInfo.hasPermission ? "Full" : "Limited")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if wifiManager.wifiInfo.isConnected {
                                Text("Connected")
                                    .font(.subheadline)
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var networkInterfacesCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Network Interface", icon: "network.badge.shield.half.filled", color: .green)
			
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Active Interface")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 6) {
                            Image(systemName: getNetworkInterfaceIcon(for: preferences.selectedNetworkInterface))
                                .foregroundStyle(.green)
                                .font(.subheadline)
                            Text(preferences.selectedNetworkInterface)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.green)
                        }
                    }
					
                    HStack {
                        Text("Type")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(getNetworkInterfaceType(for: preferences.selectedNetworkInterface))
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.blue)
                    }
					
                    HStack {
                        Text("Display Units")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(preferences.networkUnit == .bits ? "Bits/s" : "Bytes/s")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.blue)
                    }
					
                    HStack {
                        Text("Auto Scale")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(preferences.autoScaleNetwork ? "Enabled" : "Disabled")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(preferences.autoScaleNetwork ? Color.green : Color.secondary)
                    }
					
                    if !systemMonitor.networkInterfaces.isEmpty {
                        Divider()
						
                        HStack {
                            Image(systemName: "info.circle")
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                            Text("Total Interfaces Available")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(systemMonitor.networkInterfaces.count)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
    
    private var externalIPCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "External IP", icon: "globe", color: .green)
			
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("IP Address")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(externalIPManager.externalIP)
                            .font(.title3)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
					
                    if !externalIPManager.countryName.isEmpty {
                        HStack {
                            Text("Location")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Text(externalIPManager.flagEmoji)
                                    .font(.title2)
                                Text(externalIPManager.countryName)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
					
                    if !externalIPManager.countryCode.isEmpty {
                        GlassInfoRowView(label: "Country Code", value: externalIPManager.countryCode.uppercased())
                    }
					
                    if let lastUpdated = externalIPManager.lastUpdated {
                        Divider()
						
                        HStack {
                            Image(systemName: "clock")
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                            Text("Last Updated")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(formatLastUpdated(lastUpdated))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
					
                    if externalIPManager.isLoading {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Refreshing...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
    
    private var fullPowerConsumptionCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Power Consumption", icon: "bolt.fill", color: .yellow)

                if systemMonitor.powerConsumptionInfo.totalSystemPower == 0 && systemMonitor.dcInPower == 0 {
                    // No power data available from any source
                    HStack(spacing: 12) {
                        Image(systemName: "bolt.slash.fill")
                            .foregroundStyle(.secondary)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Power data unavailable")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text("macmon required for CPU/GPU watt readings. Install via: brew install macmon")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    }
                } else {
                    // Power data available from macmon or SMC
                    VStack(alignment: .leading, spacing: 8) {
                        if systemMonitor.powerConsumptionInfo.totalSystemPower > 0 {
                            HStack {
                                Image(systemName: "power")
                                    .foregroundStyle(systemPowerColor(for: systemMonitor.powerConsumptionInfo.totalSystemPower))
                                    .font(.subheadline)
                                Text("Total System")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.0f W", systemMonitor.powerConsumptionInfo.totalSystemPower))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                    .foregroundStyle(systemPowerColor(for: systemMonitor.powerConsumptionInfo.totalSystemPower))
                            }
                        }

                        if systemMonitor.powerConsumptionInfo.cpuPower > 0 {
                            GlassInfoRowView(label: "CPU", value: String(format: "%.0f W", systemMonitor.powerConsumptionInfo.cpuPower), valueColor: .orange)
                        }

                        if systemMonitor.powerConsumptionInfo.gpuPower > 0 {
                            GlassInfoRowView(label: "GPU", value: String(format: "%.0f W", systemMonitor.powerConsumptionInfo.gpuPower), valueColor: .blue)
                        }

                        if systemMonitor.ssdTemperature > 0 {
                            GlassInfoRowView(
                                label: "SSD Temp",
                                value: TemperatureMonitor.formatTemperature(systemMonitor.ssdTemperature, unit: preferences.temperatureUnit, showBoth: false),
                                valueColor: temperatureColor(for: systemMonitor.ssdTemperature)
                            )
                        }

                        if systemMonitor.dcInPower > 0 {
                            GlassInfoRowView(label: "Wall Power", value: String(format: "%.0f W", systemMonitor.dcInPower), valueColor: .green)
                        }

                        if !systemMonitor.powerHistory.isEmpty {
                            Divider().opacity(0.5)
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .foregroundStyle(.yellow)
                                    .font(.subheadline)
                                Text("Power Trend")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            PowerSparklineView(
                                data: systemMonitor.powerHistory,
                                maxWatts: systemMonitor.thermalProfile.powerRed
                            )
                            .frame(height: 40)
                        }
                    }
                }

                // Adapter info is sourced independently of macmon — show it when present
                let adapterInfo = systemMonitor.powerConsumptionInfo.adapterInfo
                if adapterInfo.isConnected && adapterInfo.wattage > 0 {
                    Divider()

                    HStack {
                        Image(systemName: getPowerAdapterIcon(for: adapterInfo.type))
                            .foregroundStyle(.green)
                            .font(.subheadline)
                        Text("Power Adapter")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(adapterInfo.wattage)W \(adapterInfo.type)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.green)
                            if !adapterInfo.model.isEmpty && adapterInfo.model != "Unknown" {
                                Text(adapterInfo.model)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    if adapterInfo.inputPower > 0 {
                        let usagePercent = (adapterInfo.inputPower / Double(adapterInfo.wattage)) * 100
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(.blue)
                                    .font(.subheadline)
                                Text("Input Power")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f W", adapterInfo.inputPower))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                                Text(String(format: "%.0f%% of capacity", usagePercent))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(getAdapterUsageColor(for: usagePercent))
                            }
                        }
                        ProgressView(value: adapterInfo.inputPower, total: Double(adapterInfo.wattage))
                            .tint(getAdapterUsageColor(for: usagePercent))
                            .scaleEffect(y: 0.8)
                    }

                    if adapterInfo.efficiency > 0 {
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "speedometer")
                                    .foregroundStyle(.purple)
                                    .font(.subheadline)
                                Text("Efficiency")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.0f%%", adapterInfo.efficiency))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(getEfficiencyColor(for: adapterInfo.efficiency))
                        }
                    }
                }
            }
        }
    }
    
    private var fullBatteryCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Battery Status", icon: getBatteryIconName(), color: getBatteryIconColor())
			
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Charge Level")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.0f%%", systemMonitor.batteryInfo.chargeLevel))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(batteryChargeColor(for: systemMonitor.batteryInfo.chargeLevel))
                        }
						
                        ProgressView(value: systemMonitor.batteryInfo.chargeLevel, total: 100)
                            .tint(batteryChargeColor(for: systemMonitor.batteryInfo.chargeLevel))
                            .scaleEffect(y: 1.5)
                    }
					
                    GlassInfoRowView(label: "Cycle Count", value: "\(systemMonitor.batteryInfo.cycleCount)")
                    GlassInfoRowView(label: "Time Remaining", value: formatTime(systemMonitor.batteryInfo.timeRemaining))
                    GlassInfoRowView(label: "Max Capacity", value: "\(systemMonitor.batteryInfo.maxCapacity)%")
					
                    if systemMonitor.batteryInfo.health != "Unknown" {
                        GlassInfoRowView(label: "Health", value: systemMonitor.batteryInfo.health)
                    }
					
                    if systemMonitor.batteryInfo.temperature > 0 {
                        GlassInfoRowView(
                            label: "Temperature",
                            value: TemperatureMonitor.formatTemperature(systemMonitor.batteryInfo.temperature, unit: preferences.temperatureUnit, showBoth: false)
                        )
                    }
					
                    if systemMonitor.batteryInfo.voltage > 0 {
                        GlassInfoRowView(label: "Voltage", value: String(format: "%.0f mV", systemMonitor.batteryInfo.voltage))
                    }
					
                    if systemMonitor.batteryInfo.amperage != 0 {
                        GlassInfoRowView(label: "Current", value: String(format: "%.0f mA", systemMonitor.batteryInfo.amperage))
                    }
					
                    HStack {
                        Text("Charging")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(systemMonitor.batteryInfo.isCharging ? "Yes" : "No")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(systemMonitor.batteryInfo.isCharging ? Color.green : Color.secondary)
                    }
                }
            }
        }
    }
    
    private var fullUPSCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "UPS Status", icon: getUPSIconName(), color: getUPSIconColor())
			
                VStack(alignment: .leading, spacing: 12) {
                    if systemMonitor.upsInfo.present && systemMonitor.upsInfo.chargeLevel > 0 {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Charge Level")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.0f%%", systemMonitor.upsInfo.chargeLevel))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(upsChargeColor(for: systemMonitor.upsInfo.chargeLevel))
                            }
							
                            ProgressView(value: systemMonitor.upsInfo.chargeLevel, total: 100)
                                .tint(upsChargeColor(for: systemMonitor.upsInfo.chargeLevel))
                                .scaleEffect(y: 1.5)
                        }
                        
                        GlassInfoRowView(label: "Name", value: systemMonitor.upsInfo.name)
                        
                        if systemMonitor.upsInfo.timeRemaining > 0 {
                            GlassInfoRowView(label: "Time Remaining", value: formatTime(systemMonitor.upsInfo.timeRemaining))
                        }
                        
                        GlassInfoRowView(label: "Power Source", value: systemMonitor.upsInfo.powerSource.isEmpty ? "AC Power" : systemMonitor.upsInfo.powerSource, 
                                       valueColor: getPowerSourceColor(for: systemMonitor.upsInfo.powerSource))
                        
                        if systemMonitor.upsInfo.voltage > 0 {
                            GlassInfoRowView(label: "Voltage", value: String(format: "%.1f V", systemMonitor.upsInfo.voltage / 1000.0))
                        }
                        
                        if systemMonitor.upsInfo.loadPercentage > 0 {
                            GlassInfoRowView(label: "Load", value: String(format: "%.1f%%", systemMonitor.upsInfo.loadPercentage))
                        }
                        
                        HStack {
                            Text("Charging")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(systemMonitor.upsInfo.isCharging ? "Yes" : "No")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(systemMonitor.upsInfo.isCharging ? .red : .green)
                        }
                    } else {
                        GlassInfoRowView(label: "Power Source", value: systemMonitor.upsInfo.powerSource.isEmpty ? "AC Power" : systemMonitor.upsInfo.powerSource, 
                                       valueColor: getPowerSourceColor(for: systemMonitor.upsInfo.powerSource))
                        
                        if !systemMonitor.upsInfo.name.isEmpty && systemMonitor.upsInfo.name != "Unknown" {
                            GlassInfoRowView(label: "Device", value: systemMonitor.upsInfo.name)
                        }
                        
                        HStack {
                            Image(systemName: "info.circle")
                                .foregroundStyle(.blue)
                                .font(.subheadline)
                            Text(systemMonitor.upsInfo.present ? "Limited UPS information" : "Checking for UPS...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
            }
        }
    }
    
    private var fullSystemInfoCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "System Information", icon: "info.circle", color: .blue)
			
                VStack(alignment: .leading, spacing: 8) {
                    GlassInfoRowView(label: "Model", value: systemMonitor.systemInfo.modelName.isEmpty ? "Loading..." : systemMonitor.systemInfo.modelName)
                    GlassInfoRowView(label: "Chip", value: systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                    GlassInfoRowView(label: "macOS", value: systemMonitor.systemInfo.macOSVersion)
                    GlassInfoRowView(label: "Kernel", value: systemMonitor.systemInfo.kernelVersion)
                    GlassInfoRowView(label: "Uptime", value: formatUptime(systemMonitor.systemInfo.uptime))
                    GlassInfoRowView(label: "Boot Time", value: formatBootTime(systemMonitor.systemInfo.bootTime))
					
                    let totalPhysicalMemory = Double(ProcessInfo.processInfo.physicalMemory) / (1000 * 1000 * 1000)
                    GlassInfoRowView(label: "Physical Memory", value: String(format: "%.0f GB", totalPhysicalMemory))
                    GlassInfoRowView(label: "Build",
                                     value: systemDetails.buildNumber.isEmpty ? "Loading..." : systemDetails.buildNumber)
                    GlassInfoRowView(label: "Hostname",
                                     value: systemDetails.hostname.isEmpty ? "Loading..." : systemDetails.hostname)
                    GlassInfoRowView(label: "Serial Number",
                                     value: systemDetails.serialNumber.isEmpty ? "Loading..." : systemDetails.serialNumber)
                    GlassInfoRowView(label: "Time Machine",
                                     value: timeMachineStatusText,
                                     valueColor: timeMachineStatusColor)
                }
            }
        }
    }

    private var timeMachineStatusText: String {
        let info = systemMonitor.timeMachineInfo
        guard info.isConfigured else { return "Not configured" }
        if info.isBackingUp { return "Backing up…" }
        guard let last = info.lastBackupDate else { return "No backups yet" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last backup \(formatter.localizedString(for: last, relativeTo: Date()))"
    }

    private var timeMachineStatusColor: Color {
        let info = systemMonitor.timeMachineInfo
        guard info.isConfigured else { return .secondary }
        if info.isBackingUp { return .blue }
        if let last = info.lastBackupDate {
            let hoursAgo = Date().timeIntervalSince(last) / 3600
            if hoursAgo > 48 { return .orange }    // older than 2 days
            if hoursAgo > 168 { return .red }      // older than a week
        }
        return .green
    }

    private var temperatureCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "CPU Temperature & Cooling", icon: "thermometer", color: .red)
			
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Avg. CPU Temperature")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(TemperatureMonitor.formatTemperature(systemMonitor.cpuTemperature,
                                                                unit: preferences.temperatureUnit,
                                                                showBoth: false))
                            .font(.title2)
                            .fontWeight(.bold)
                            .monospacedDigit()
                            .foregroundStyle(temperatureColor(for: systemMonitor.cpuTemperature))
                    }
					
                    Divider()
					
                    // Fan rows — individual per fan if SMC data available, else single estimated row
                    let fanSpeeds = systemMonitor.fanInfo.speeds
                    let fanCount = fanSpeeds.count

                    if fanCount > 0 {
                        ForEach(0..<fanCount, id: \.self) { i in
                            let rpm = Double(fanSpeeds[i])
                            let label = fanCount == 1 ? "Fan Speed" : "Fan \(i + 1)"
                            let targets = systemMonitor.fanInfo.targetSpeeds

                            HStack {
                                HStack(spacing: 4) {
                                    Image(systemName: "fan")
                                        .foregroundStyle(.blue)
                                        .font(.subheadline)
                                    Text(label)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(String(format: "%.0f RPM", rpm))
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .monospacedDigit()
                                        .foregroundStyle(fanSpeedColor(for: rpm))
                                    if i < targets.count {
                                        Text(String(format: "Target: %d RPM", targets[i]))
                                            .font(.subheadline)
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            if i < fanCount - 1 {
                                Divider()
                            }
                        }
                    } else {
                        // Estimated fallback — single row
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "fan")
                                    .foregroundStyle(.blue)
                                    .font(.subheadline)
                                Text("Fan Speed")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.0f RPM", systemMonitor.fanInfo.rpm))
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                    .foregroundStyle(fanSpeedColor(for: systemMonitor.fanInfo.rpm))
                                Text("Estimated")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                    }

                    HStack {
                        HStack(spacing: 4) {
                            Image(systemName: getThermalPressureIcon(for: systemMonitor.fanInfo.thermalState))
                                .foregroundStyle(getThermalPressureColor(for: systemMonitor.fanInfo.thermalState))
                                .font(.subheadline)
                            Text("Thermal Pressure")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(systemMonitor.fanInfo.thermalPressure)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(getThermalPressureColor(for: systemMonitor.fanInfo.thermalState))
                    }
					
                    if !systemMonitor.cpuTemperatureHistory.isEmpty {
                        Divider()
						
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .foregroundStyle(.red)
                                    .font(.subheadline)
                                Text("Temperature Trend")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                let avgTemp = systemMonitor.cpuTemperatureHistory.reduce(0, +) / Double(systemMonitor.cpuTemperatureHistory.count)
                                let maxTemp = systemMonitor.cpuTemperatureHistory.max() ?? 0
                                
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("Avg: \(TemperatureMonitor.formatTemperature(avgTemp, unit: preferences.temperatureUnit, showBoth: false))")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                    Text("Peak: \(TemperatureMonitor.formatTemperature(maxTemp, unit: preferences.temperatureUnit, showBoth: false))")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(temperatureColor(for: maxTemp))
                                }
                            }
                            
                            SparklineView(
                                data: systemMonitor.cpuTemperatureHistory,
                                lineColor: temperatureColor(for: systemMonitor.cpuTemperature),
                                lineWidth: 2
                            )
                            .frame(height: 35)
                        }
                    }
					
                    HStack {
                        if TemperatureMonitor.hasTemperatureSensors() {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.subheadline)
                            Text("Real sensors")
                                .font(.subheadline)
                                .foregroundStyle(.green)
                        } else {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.blue)
                                .font(.subheadline)
                            Text("Estimated")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        
                        Spacer()
                        
                        if TemperatureMonitor.shouldSuggestToolInstallation() {
                            Button("Install macmon") {
                                showMacmonInstallation()
                            }
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
    }
    
    private var systemResourcesCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "System Resources", icon: "gear", color: .gray)
			
                VStack(alignment: .leading, spacing: 8) {
                    GlassInfoRowView(label: "CPU Cores", value: "\(ProcessInfo.processInfo.processorCount)")
                    
                    GlassInfoRowView(label: "Active Cores", value: "\(ProcessInfo.processInfo.activeProcessorCount)")
                    
                    let processCount = systemMonitor.topProcesses.count + systemMonitor.topMemoryProcesses.count
                    GlassInfoRowView(label: "Running Processes", value: "\(processCount)")
                    
                    var loadAvg = [Double](repeating: 0, count: 3)
                    let result = getloadavg(&loadAvg, 3)
                    if result != -1 {
                        Divider()
						
                        HStack {
                            Text("Load Average")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("1m: \(String(format: "%.2f", loadAvg[0]))")
                                    .font(.subheadline)
                                    .monospacedDigit()
                                Text("5m: \(String(format: "%.2f", loadAvg[1]))")
                                    .font(.subheadline)
                                    .monospacedDigit()
                                Text("15m: \(String(format: "%.2f", loadAvg[2]))")
                                    .font(.subheadline)
                                    .monospacedDigit()
                            }
                        }
                    }
					
                    if ProcessInfo.processInfo.thermalState != .nominal {
                        Divider()
						
                        HStack {
                            Image(systemName: "thermometer")
                                .foregroundStyle(getThermalStateColor())
                                .font(.subheadline)
                            Text("Thermal State")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(getThermalStateText())
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(getThermalStateColor())
                        }
                    }
                }
            }
        }
    }
    
    private var systemOverviewCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "System Overview", icon: "desktopcomputer", color: .blue)
			
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 8) {
                    GlassInfoRowView(label: "Model", value: systemMonitor.systemInfo.modelName.isEmpty ? "Loading..." : systemMonitor.systemInfo.modelName)
                    GlassInfoRowView(label: "Uptime", value: formatUptime(systemMonitor.systemInfo.uptime))
                    GlassInfoRowView(label: "macOS", value: systemMonitor.systemInfo.macOSVersion)
                    GlassInfoRowView(label: "Chip", value: systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                }
            }
        }
    }
    
    private var quickBatteryCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 8) {
                EnhancedCardHeaderView(title: "Battery", icon: getBatteryIconName(), color: getBatteryIconColor())
			
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Charge Level")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f%%", systemMonitor.batteryInfo.chargeLevel))
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundStyle(batteryChargeColor(for: systemMonitor.batteryInfo.chargeLevel))
                    }
					
                    Spacer()
					
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(systemMonitor.batteryInfo.isCharging ? "Charging" : "Not Charging")
                            .font(.subheadline)
                            .foregroundStyle(systemMonitor.batteryInfo.isCharging ? Color.green : Color.secondary)
                        if systemMonitor.batteryInfo.timeRemaining > 0 {
                            Text(formatTime(systemMonitor.batteryInfo.timeRemaining))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
    
    private var quickUPSCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 8) {
                EnhancedCardHeaderView(title: "UPS", icon: getUPSIconName(), color: getUPSIconColor())
			
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Power Source")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(systemMonitor.upsInfo.powerSource.isEmpty ? "AC Power" : systemMonitor.upsInfo.powerSource)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(getPowerSourceColor(for: systemMonitor.upsInfo.powerSource))
                    }
					
                    Spacer()
					
                    if systemMonitor.upsInfo.chargeLevel > 0 {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Charge")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.0f%%", systemMonitor.upsInfo.chargeLevel))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(upsChargeColor(for: systemMonitor.upsInfo.chargeLevel))
                        }
                    }
                }
            }
        }
    }
    
    private var fullCPUCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "CPU Usage", icon: "cpu", color: .orange)
			
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Current Usage")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f%%", systemMonitor.cpuUsage))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)))
                        }
						
                        ProgressView(value: systemMonitor.cpuUsage, total: 100)
                            .tint(usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)))
                            .scaleEffect(y: 1.5)
                    }
					
                    HStack {
                        HStack(spacing: 4) {
                            Image(systemName: "cpu.fill")
                                .foregroundStyle(.orange)
                                .font(.subheadline)
                            Text(systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
						
                        Spacer()
						
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .foregroundStyle(.blue)
                                .font(.subheadline)
                            Text("Multi-core")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
					
                    if !systemMonitor.cpuHistory.isEmpty {
                        Divider()
						
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .foregroundStyle(.orange)
                                    .font(.subheadline)
                                Text("Usage Trend")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
								
                                let avgUsage = systemMonitor.cpuHistory.reduce(0, +) / Double(systemMonitor.cpuHistory.count)
                                let maxUsage = systemMonitor.cpuHistory.max() ?? 0
								
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("Avg: \(String(format: "%.1f%%", avgUsage))")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Text("Peak: \(String(format: "%.1f%%", maxUsage))")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(usageColor(for: maxUsage, thresholds: (30, 70)))
                                }
                            }
							
                            SparklineView(
                                data: systemMonitor.cpuHistory,
                                lineColor: usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)),
                                lineWidth: 2
                            )
                            .frame(height: 35)
                        }
                    }
					
                    if !systemMonitor.cpuCoreUsages.isEmpty {
                        Divider()
                        HStack {
                            Image(systemName: "cpu").foregroundStyle(.orange).font(.subheadline)
                            Text("Per-Core").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            if systemMonitor.pCoreCount > 0 {
                                HStack(spacing: 6) {
                                    HStack(spacing: 3) { Circle().fill(Color.orange).frame(width: 5, height: 5); Text("P").font(.system(size: 11)).foregroundStyle(.secondary) }
                                    HStack(spacing: 3) { Circle().fill(Color.blue).frame(width: 5, height: 5); Text("E").font(.system(size: 11)).foregroundStyle(.secondary) }
                                }
                            }
                        }
                        CoreUsageGridView(coreUsages: systemMonitor.cpuCoreUsages, pCoreCount: systemMonitor.pCoreCount)
                    }

                    if !systemMonitor.topProcesses.isEmpty {
                        Divider()
						
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(.orange)
                                    .font(.subheadline)
                                Text("Top CPU Processes")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
							
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(systemMonitor.topProcesses.prefix(5)) { process in
                                    enhancedProcessRowView(process: process, isCPUView: true)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private var fullMemoryCard: some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "Memory Usage", icon: "memorychip", color: .blue)
			
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Used Memory")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f GB / %.1f GB", systemMonitor.memoryUsage.used, systemMonitor.memoryUsage.total))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(memoryUsageColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                        }
						
                        ProgressView(value: systemMonitor.memoryUsage.used, total: systemMonitor.memoryUsage.total)
                            .tint(memoryUsageColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                            .scaleEffect(y: 1.5)
                    }
					
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 8, height: 8)
                                Text("Free")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
							
                            Spacer()
                            
                            let freeMemory = systemMonitor.memoryUsage.total - systemMonitor.memoryUsage.used
                            let freePercent = (freeMemory / systemMonitor.memoryUsage.total) * 100
                            
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f GB", freeMemory))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.green)
                                Text(String(format: "%.1f%%", freePercent))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.green)
                            }
                        }
                        
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 8, height: 8)
                                Text("Used")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            let usedPercent = (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
                            
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f GB", systemMonitor.memoryUsage.used))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.blue)
                                Text(String(format: "%.1f%%", usedPercent))
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                            }
                        }
                        
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(memoryPressureColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                                    .frame(width: 8, height: 8)
                                Text("Pressure")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            Text(memoryPressureText(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(memoryPressureColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                        }
                    }
					
                    if !systemMonitor.memoryHistory.isEmpty {
                        Divider()
                        HStack {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .foregroundStyle(.blue)
                                .font(.subheadline)
                            Text("Memory Trend")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        MemorySparklineView(data: systemMonitor.memoryHistory)
                            .frame(height: 40)
                    }

                    if !systemMonitor.topMemoryProcesses.isEmpty {
                        Divider()
						
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(.blue)
                                    .font(.subheadline)
                                Text("Top Memory Processes")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                let totalMemUsage = systemMonitor.topMemoryProcesses.prefix(5).reduce(0) { $0 + $1.memoryUsage }
                                Text("Total: \(String(format: "%.1f%%", totalMemUsage))")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .opacity(0.7)
                                    .monospacedDigit()
                            }
							
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(systemMonitor.topMemoryProcesses.prefix(5)) { process in
                                    enhancedProcessRowView(process: process, isCPUView: false)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func getWiFiCardColor() -> Color {
        if wifiManager.wifiInfo.isConnected {
            return getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength)
        } else if !wifiManager.wifiInfo.hasPermission {
            return .orange
        } else {
            return .secondary
        }
    }
    
    private func getSignalBars(for percentage: Int) -> Int {
        switch percentage {
        case 75...100:
            return 4
        case 50..<75:
            return 3
        case 25..<50:
            return 2
        case 10..<25:
            return 1
        default:
            return 0
        }
    }
    
    private func getPowerAdapterIcon(for type: String) -> String {
        switch type.lowercased() {
        case "magsafe 3", "magsafe3":
            return "cable.connector"
        case "magsafe":
            return "cable.connector"
        case "usb-c", "usbc":
            return "cable.connector.horizontal"
        case "lightning":
            return "bolt.fill"
        default:
            return "cable.connector"
        }
    }
    
    private func getAdapterUsageColor(for percentage: Double) -> Color {
        switch percentage {
        case 0..<50:
            return .green
        case 50..<75:
            return .yellow
        case 75..<90:
            return .orange
        case 90...100:
            return .red
        default:
            return .gray
        }
    }
    
    private func getEfficiencyColor(for efficiency: Double) -> Color {
        switch efficiency {
        case 90...100:
            return .green
        case 70..<90:
            return .yellow
        case 50..<70:
            return .orange
        case 0..<50:
            return .red
        default:
            return .gray
        }
    }
    
    private func temperatureColor(for celsius: Double) -> Color {
        systemMonitor.thermalProfile.temperatureColor(celsius)
    }

    private func systemPowerColor(for watts: Double) -> Color {
        systemMonitor.thermalProfile.powerColor(watts)
    }
    
    private func getThermalStateColor() -> Color {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            return .green
        case .fair:
            return .yellow
        case .serious:
            return .orange
        case .critical:
            return .red
        @unknown default:
            return .gray
        }
    }
    
    private func getThermalStateText() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            return "Normal"
        case .fair:
            return "Fair"
        case .serious:
            return "Serious"
        case .critical:
            return "Critical"
        @unknown default:
            return "Unknown"
        }
    }
    
    private func getNetworkInterfaceIcon(for interface: String) -> String {
        switch interface.lowercased() {
        case let iface where iface.hasPrefix("en"):
            return "cable.connector"
        case let iface where iface.hasPrefix("wl") || iface.contains("wifi"):
            return "wifi"
        case "bond0":
            return "point.3.connected.trianglepath.dotted"
        case let iface where iface.hasPrefix("bridge"):
            return "network.badge.shield.half.filled"
        case let iface where iface.hasPrefix("utun") || iface.hasPrefix("ipsec"):
            return "lock.shield"
        default:
            return "network"
        }
    }
    
    private func getNetworkInterfaceType(for interface: String) -> String {
        switch interface.lowercased() {
        case "all":
            return "All Interfaces"
        case let iface where iface.hasPrefix("en"):
            return "Ethernet"
        case let iface where iface.hasPrefix("wl") || iface.contains("wifi"):
            return "Wi-Fi"
        case "bond0":
            return "Bonded Interface"
        case let iface where iface.hasPrefix("bridge"):
            return "Bridge"
        case let iface where iface.hasPrefix("utun") || iface.hasPrefix("ipsec"):
            return "VPN Tunnel"
        case let iface where iface.hasPrefix("lo"):
            return "Loopback"
        default:
            return "Network Interface"
        }
    }
    
    private func formatLastUpdated(_ date: Date) -> String {
        let formatter = DateFormatter()
        let now = Date()
        let timeInterval = now.timeIntervalSince(date)
        
        if timeInterval < 60 {
            return "Just now"
        } else if timeInterval < 3600 {
            let minutes = Int(timeInterval / 60)
            return "\(minutes)m ago"
        } else if timeInterval < 86400 {
            let hours = Int(timeInterval / 3600)
            return "\(hours)h ago"
        } else {
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }
    }
    
    private func enhancedProcessRowView(process: SystemProcessInfo, isCPUView: Bool) -> some View {
        StatsProcessRow(process: process, isCPUView: isCPUView)
    }
    
    private func getBatteryIconName() -> String {
        batteryIconName(charge: systemMonitor.batteryInfo.chargeLevel,
                        isCharging: systemMonitor.batteryInfo.isCharging)
    }

    private func getBatteryIconColor() -> Color {
        batteryIconColor(charge: systemMonitor.batteryInfo.chargeLevel,
                         isCharging: systemMonitor.batteryInfo.isCharging)
    }

    private func getUPSIconName() -> String {
        batteryIconName(charge: systemMonitor.upsInfo.chargeLevel,
                        isCharging: systemMonitor.upsInfo.isCharging)
    }

    private func getUPSIconColor() -> Color {
        batteryIconColor(charge: systemMonitor.upsInfo.chargeLevel,
                         isCharging: systemMonitor.upsInfo.isCharging)
    }
    
    private func showMacmonInstallation() {
        print("Opening macmon installation guide")
        if let url = URL(string: "https://github.com/vladkens/macmon") {
            NSWorkspace.shared.open(url)
        }
    }
    
    private func getExternalDrives() -> [ExternalDrive] {
        var drives: [ExternalDrive] = []
        
        if let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeIsRemovableKey,
            .volumeIsEjectableKey,
            .volumeIsInternalKey,
            .volumeLocalizedFormatDescriptionKey
        ], options: [.skipHiddenVolumes]) {
            for volume in volumes {
                do {
                    let resourceValues = try volume.resourceValues(forKeys: [
                        .volumeNameKey,
                        .volumeTotalCapacityKey,
                        .volumeAvailableCapacityKey,
                        .volumeIsRemovableKey,
                        .volumeIsEjectableKey,
                        .volumeIsInternalKey,
                        .volumeLocalizedFormatDescriptionKey
                    ])
                    
                    let path = volume.path
                    let name = resourceValues.volumeName ?? "Unknown"
                    let isInternal = resourceValues.volumeIsInternal ?? true
                    let isRemovable = resourceValues.volumeIsRemovable ?? false
                    let isEjectable = resourceValues.volumeIsEjectable ?? false
                    
                    guard !path.hasPrefix("/System") && 
                          !path.hasPrefix("/private") &&
                          !path.hasPrefix("/usr") &&
                          !path.hasPrefix("/dev") &&
                          path != "/" &&
                          path != "/System/Volumes/Data" else {
                        continue
                    }
                    
                    guard !path.contains("/Library/Developer/CoreSimulator") &&
                          !path.contains("CoreSimulator") else {
                        print("Skipping simulator volume: \(name) at \(path)")
                        continue
                    }
                    
                    guard !name.lowercased().contains("time machine") &&
                          !path.contains(".timemachine") &&
                          !path.contains("TimeMachine") else {
                        print("Skipping Time Machine volume: \(name) at \(path)")
                        continue
                    }
                    
                    guard !name.lowercased().contains("simulator") &&
                          !name.lowercased().contains("watchos") &&
                          !name.lowercased().contains("ios") else {
                        print("Skipping simulator volume by name: \(name)")
                        continue
                    }
                    
                    var shouldInclude = false
                    
                    if path.hasPrefix("/Volumes/") {
                        if name != "Macintosh HD" && !path.hasSuffix("/Macintosh HD") {
                            shouldInclude = true
                        }
                    } else if path.hasPrefix("/Users/") && 
                            (path.contains("pCloud") || 
                             path.contains("Dropbox") || 
                             path.contains("Google Drive") || 
                             path.contains("OneDrive") || 
                             path.contains("iCloud") ||
                             path.contains("Box") ||
                             path.contains("Drive")) {
                        shouldInclude = true
                        print("Found cloud drive: \(name) at \(path)")
                    } else if (isRemovable || isEjectable) && !isInternal {
                        shouldInclude = true
                    }
                    
                    if shouldInclude {
                        let totalCapacity = resourceValues.volumeTotalCapacity ?? 0
                        let availableCapacity = resourceValues.volumeAvailableCapacity ?? 0
                        let fileSystem = resourceValues.volumeLocalizedFormatDescription ?? "Unknown"
                        
                        let isCloudDrive = path.hasPrefix("/Users/") && (path.contains("pCloud") || path.contains("Dropbox") || path.contains("Google Drive") || path.contains("OneDrive") || path.contains("iCloud") || path.contains("Box") || path.contains("Drive"))
                        
                        if !isCloudDrive {
                            guard totalCapacity > 100_000_000 else {
                                continue
                            }
                        }
                        
                        let totalSpaceGB = totalCapacity > 0 ? Double(totalCapacity) / (1000 * 1000 * 1000) : 0
                        let freeSpaceGB = availableCapacity > 0 ? Double(availableCapacity) / (1000 * 1000 * 1000) : 0
                        
                        let displayTotalSpace = totalSpaceGB > 0 ? totalSpaceGB : 0
                        let displayFreeSpace = freeSpaceGB > 0 ? freeSpaceGB : 0
                        
                        let drive = ExternalDrive(
                            mountPoint: path,
                            displayName: name,
                            fileSystem: fileSystem,
                            totalSpace: displayTotalSpace,
                            freeSpace: displayFreeSpace,
                            isRemovable: isRemovable,
                            isEjectable: isEjectable,
                            deviceName: name
                        )
                        
                        drives.append(drive)
                        print("Found external drive: \(name) at \(path) (removable: \(isRemovable), ejectable: \(isEjectable), internal: \(isInternal))")
                    }
                    
                } catch {
                    print("Error getting volume info for \(volume): \(error)")
                }
            }
        }
        
        return drives.sorted { $0.displayName < $1.displayName }
    }
    
    private func externalDriveRow(drive: ExternalDrive) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: drive.isRemovable ? "externaldrive.fill" : "internaldrive.fill")
                        .foregroundStyle(.purple)
                        .font(.subheadline)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(drive.displayName)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                        
                        HStack(spacing: 8) {
                            Text(drive.fileSystem)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            
                            if drive.isEjectable {
                                Text("Ejectable")
                                    .font(.subheadline)
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
                
                let usedSpace = drive.totalSpace - drive.freeSpace
                let usedPercentage = (usedSpace / drive.totalSpace) * 100
                
                HStack {
                    Text("Usage")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "%.1f%% (%.1f GB / %.1f GB)", usedPercentage, usedSpace, drive.totalSpace))
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.purple)
                }
                
                ProgressView(value: usedSpace, total: drive.totalSpace)
                    .tint(.purple)
                    .scaleEffect(y: 0.8)
            }
            
            Spacer()
            
            if drive.isEjectable {
                Button(action: {
                    ejectDrive(at: drive.mountPoint)
                }) {
                    Image(systemName: "eject")
                        .foregroundStyle(.blue)
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .help("Eject \(drive.displayName)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    private func ejectDrive(at mountPoint: String) {
        guard let url = URL(string: "file://\(mountPoint)") else { return }
        
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: url)
            print("Successfully ejected drive at \(mountPoint)")
        } catch {
            print("Failed to eject drive at \(mountPoint): \(error)")
        }
    }
}
