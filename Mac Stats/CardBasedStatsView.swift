//
//  CardBasedStatsView.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI

struct CardBasedStatsView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager
    @EnvironmentObject var externalIPManager: ExternalIPManager
    @EnvironmentObject var wifiManager: WiFiManager
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {
        VStack(spacing: 0) {
            // Header with glass effect
            headerView
            
            // Content with two vertical columns
            ScrollView {
                HStack(alignment: .top, spacing: 12) {
                    // Left Column
                    VStack(spacing: 12) {
                        // System Info
                        systemInfoCard()
                        
                        // Memory
                        memoryCard()
                        
                        // Disk
                        diskCard()
                        
                        // UPS/Battery
                        if systemMonitor.batteryInfo.present {
                            batteryCard()
                        } else if systemMonitor.upsInfo.present && systemMonitor.upsInfo.name != "Power Device" {
                            upsCard()
                        }
                        
                        // WiFi
                        wifiCard()
                    }
                    .frame(maxWidth: .infinity)
                    
                    // Right Column
                    VStack(spacing: 12) {
                        // CPU
                        cpuCard()
                        // Network
                        networkCard()
                        // Power Consumption
                        powerConsumptionCard()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
        }
        .frame(minWidth: 800, minHeight: 600)
        .liquidGlassWindow(material: LiquidGlassTheme.windowMaterial)
        .onAppear {
            print("CardBasedStatsView appeared")
            print("Debug - Current CPU: \(systemMonitor.cpuUsage)")
            print("Debug - Current Memory: \(systemMonitor.memoryUsage)")
            print("Debug - Current Disk: \(systemMonitor.diskUsage)")
            print("Debug - Current System Info: \(systemMonitor.systemInfo)")
            print("Debug - Initial data loaded: \(systemMonitor.initialDataLoaded)")
            
            // Force refresh if data appears to be empty
            if !systemMonitor.initialDataLoaded {
                print("Data not loaded, forcing refresh...")
                systemMonitor.refreshAllData()
            }
        }
    }
    
    // MARK: - Header View with Glass Effect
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
                    openWindow(id: "settings")
                }, material: .thin) {
                    Text("Settings")
                }
            }
        }
        .glassToolbar(material: LiquidGlassTheme.headerMaterial)
    }
    
    // MARK: - Card Views with Enhanced Glass Effects
    
    private func systemInfoCard() -> some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "System Information", icon: "info.circle", color: .blue)
                
                VStack(alignment: .leading, spacing: 8) {
                    GlassInfoRowView(label: "Model", value: systemMonitor.systemInfo.modelName.isEmpty ? "Loading..." : systemMonitor.systemInfo.modelName)
                    GlassInfoRowView(label: "Chip", value: systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                    GlassInfoRowView(label: "macOS", value: systemMonitor.systemInfo.macOSVersion)
                    GlassInfoRowView(label: "Uptime", value: formatUptime(systemMonitor.systemInfo.uptime))
                    GlassInfoRowView(label: "Boot Time", value: formatBootTime(systemMonitor.systemInfo.bootTime))
                    if systemMonitor.processCount > 0 {
                        GlassInfoRowView(label: "Processes", value: "\(systemMonitor.processCount)")
                        GlassInfoRowView(label: "Threads", value: "\(systemMonitor.threadCount)")
                    }
                }
            }
        }
    }
    
    private func cpuCard() -> some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                EnhancedCardHeaderView(title: "CPU Usage", icon: "cpu", color: .orange)
                
                VStack(alignment: .leading, spacing: 12) {
                    // CPU Usage Progress with enhanced glass styling
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Current Usage")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f%%", systemMonitor.cpuUsage))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        
                        GlassProgressView(
                            value: systemMonitor.cpuUsage,
                            total: 100,
                            color: usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)),
                            height: 8
                        )
                    }
                    
                    // CPU Info Row
                    HStack {
                        HStack(spacing: 4) {
                            Image(systemName: "cpu.fill")
                                .foregroundStyle(.orange)
                                .font(.caption)
                            Text(systemMonitor.systemInfo.chipInfo.isEmpty ? "Loading..." : systemMonitor.systemInfo.chipInfo)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .foregroundStyle(.blue)
                                .font(.caption)
                            Text("Multi-core")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    // CPU Sparkline with enhanced info
                    if !systemMonitor.cpuHistory.isEmpty {
                        Divider()
                            .opacity(0.5)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .foregroundStyle(.orange)
                                    .font(.caption)
                                Text("Usage Trend")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                let avgUsage = systemMonitor.cpuHistory.reduce(0, +) / Double(systemMonitor.cpuHistory.count)
                                let maxUsage = systemMonitor.cpuHistory.max() ?? 0
                                
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("Avg: \(String(format: "%.1f%%", avgUsage))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                    Text("Peak: \(String(format: "%.1f%%", maxUsage))")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundStyle(usageColor(for: maxUsage, thresholds: (30, 70)))
                                }
                            }
                            
                            GlassSparklineView(
                                data: systemMonitor.cpuHistory,
                                lineColor: usageColor(for: systemMonitor.cpuUsage, thresholds: (30, 70)),
                                lineWidth: 2
                            )
                            .frame(height: 35)
                        }
                    }

                    // Load Averages
                    if systemMonitor.cpuLoadAverages.one > 0 {
                        Divider().opacity(0.5)
                        HStack {
                            Image(systemName: "chart.bar.fill")
                                .foregroundStyle(.orange)
                                .font(.caption)
                            Text("Load Average")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 12) {
                                ForEach([
                                    (systemMonitor.cpuLoadAverages.one, "1m"),
                                    (systemMonitor.cpuLoadAverages.five, "5m"),
                                    (systemMonitor.cpuLoadAverages.fifteen, "15m")
                                ], id: \.1) { value, label in
                                    VStack(alignment: .center, spacing: 1) {
                                        Text(String(format: "%.2f", value))
                                            .font(.caption)
                                            .monospacedDigit()
                                        Text(label)
                                            .font(.system(size: 8))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    // Per-core CPU breakdown
                    if !systemMonitor.cpuCoreUsages.isEmpty {
                        Divider().opacity(0.5)
                        HStack {
                            Image(systemName: "cpu").foregroundStyle(.orange).font(.caption)
                            Text("Per-Core").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if systemMonitor.pCoreCount > 0 {
                                HStack(spacing: 6) {
                                    HStack(spacing: 3) { Circle().fill(Color.orange).frame(width: 5, height: 5); Text("P").font(.system(size: 8)).foregroundStyle(.secondary) }
                                    HStack(spacing: 3) { Circle().fill(Color.blue).frame(width: 5, height: 5); Text("E").font(.system(size: 8)).foregroundStyle(.secondary) }
                                }
                            }
                        }
                        CoreUsageGridView(coreUsages: systemMonitor.cpuCoreUsages, pCoreCount: systemMonitor.pCoreCount)
                    }

                    // CPU Temperature
                    Divider()
                        .opacity(0.5)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "thermometer")
                                    .foregroundStyle(.red)
                                    .font(.subheadline)
                                Text("Temperature")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(TemperatureMonitor.formatTemperature(systemMonitor.cpuTemperature,
                                                                            unit: preferences.temperatureUnit,
                                                                            showBoth: false))
                                        .font(.subheadline)
                                        .fontWeight(.semibold)
                                        .monospacedDigit()
                                        .foregroundStyle(temperatureColor(for: systemMonitor.cpuTemperature))
                                    
                                    // Temperature sparkline
                                    if !systemMonitor.cpuTemperatureHistory.isEmpty {
                                        GlassSparklineView(
                                            data: systemMonitor.cpuTemperatureHistory,
                                            lineColor: temperatureColor(for: systemMonitor.cpuTemperature),
                                            lineWidth: 1.5,
                                            fillGradient: false
                                        )
                                        .frame(width: 80, height: 20)
                                    }
                                }
                            }
                            
                            HStack {
                                if TemperatureMonitor.hasTemperatureSensors() {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .font(.caption)
                                    Text("Real sensors")
                                        .font(.caption)
                                        .foregroundStyle(.green)
                                } else {
                                    Image(systemName: "info.circle.fill")
                                        .foregroundStyle(.blue)
                                        .font(.caption)
                                    Text("Estimated")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                
                                Spacer()
                                
                                // Temperature stats
                                if !systemMonitor.cpuTemperatureHistory.isEmpty {
                                    let avgTemp = systemMonitor.cpuTemperatureHistory.reduce(0, +) / Double(systemMonitor.cpuTemperatureHistory.count)
                                    let maxTemp = systemMonitor.cpuTemperatureHistory.max() ?? 0
                                    
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text("Avg: \(TemperatureMonitor.formatTemperature(avgTemp, unit: preferences.temperatureUnit, showBoth: false))")
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                        Text("Peak: \(TemperatureMonitor.formatTemperature(maxTemp, unit: preferences.temperatureUnit, showBoth: false))")
                                            .font(.caption)
                                            .monospacedDigit()
                                            .foregroundStyle(temperatureColor(for: maxTemp))
                                    }
                                }
                                
                                if TemperatureMonitor.shouldSuggestToolInstallation() {
                                    GlassButton(action: {
                                        showMacmonInstallation()
                                    }, material: .ultraThin) {
                                        Text("Install macmon")
                                            .font(.caption)
                                    }
                                }
                            }
                    }
                    
                    if systemMonitor.gpuTemperature > 0 {
                        InfoRowView(
                            label: "GPU Temp",
                            value: TemperatureMonitor.formatTemperature(systemMonitor.gpuTemperature, unit: preferences.temperatureUnit, showBoth: false),
                            valueColor: temperatureColor(for: systemMonitor.gpuTemperature)
                        )
                    }

                    // Fan Speed Information
                    Divider()
                        .opacity(0.5)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: "fan")
                                .foregroundStyle(.blue)
                                .font(.subheadline)
                            Text("Fan Speed")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            
                            if systemMonitor.fanInfo.isEstimate {
                                Text("No fans")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.secondary)
                            } else {
                                VStack(alignment: .trailing, spacing: 2) {
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(String(format: "%.0f RPM", systemMonitor.fanInfo.rpm))
                                            .font(.subheadline)
                                            .fontWeight(.semibold)
                                            .monospacedDigit()
                                            .foregroundStyle(fanSpeedColor(for: systemMonitor.fanInfo.rpm))
                                        if let target = systemMonitor.fanInfo.targetSpeeds.first {
                                            Text(String(format: "Target: %d RPM", target))
                                                .font(.caption2)
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }

                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: getThermalPressureIcon(for: systemMonitor.fanInfo.thermalState))
                                    .foregroundStyle(getThermalPressureColor(for: systemMonitor.fanInfo.thermalState))
                                    .font(.caption)
                                Text("Thermal: \(systemMonitor.fanInfo.thermalPressure)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if !systemMonitor.fanInfo.isEstimate {
                                Text(String(format: "%.0f%% of max", (systemMonitor.fanInfo.rpm / systemMonitor.fanInfo.maxRPM) * 100))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if !systemMonitor.fanInfo.isEstimate {
                            // Mini fan speed progress bar with glass effect
                            GlassProgressView(
                                value: systemMonitor.fanInfo.rpm,
                                total: systemMonitor.fanInfo.maxRPM,
                                color: fanSpeedColor(for: systemMonitor.fanInfo.rpm),
                                height: 6
                            )
                        }
                    }
                    
                    // Top CPU Processes with enhanced display
                    if !systemMonitor.topProcesses.isEmpty {
                        Divider()
                            .opacity(0.5)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(.orange)
                                    .font(.caption)
                                Text("Top CPU Processes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                Text("\(systemMonitor.topProcesses.count) of \(systemMonitor.topProcesses.count) shown")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .opacity(0.7)
                            }
                            
                            VStack(alignment: .leading, spacing: 6) {
                                if systemMonitor.initialDataLoaded {
                                    ForEach(systemMonitor.topProcesses.prefix(5)) { process in
                                        enhancedGlassProcessRowView(process: process, isCPUView: true)
                                    }
                                } else {
                                    Text("Loading...")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .center)
                                        .padding(.vertical, 10)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func memoryCard() -> some View {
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
                                .monospacedDigit()
                        }
                        
                        GlassProgressView(
                            value: systemMonitor.memoryUsage.used,
                            total: systemMonitor.memoryUsage.total,
                            color: memoryUsageColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100),
                            height: 8
                        )
                    }
                    
                    // Enhanced memory breakdown
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 8, height: 8)
                                Text("Free")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            let freeMemory = systemMonitor.memoryUsage.total - systemMonitor.memoryUsage.used
                            let freePercent = (freeMemory / systemMonitor.memoryUsage.total) * 100
                            
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f GB", freeMemory))
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.green)
                                Text(String(format: "%.1f%%", freePercent))
                                    .font(.caption2)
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
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            let usedPercent = (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100
                            
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f GB", systemMonitor.memoryUsage.used))
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                                Text(String(format: "%.1f%%", usedPercent))
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                            }
                        }
                        
                        // Memory pressure indicator
                        HStack {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(memoryPressureColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                                    .frame(width: 8, height: 8)
                                Text("Pressure")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            Text(memoryPressureText(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(memoryPressureColor(for: systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100))
                        }
                    }
                    
                    // Memory composition breakdown (App / Wired / Compressed / Cached)
                    if systemMonitor.memoryComposition.app > 0 {
                        Divider().opacity(0.5)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "square.3.layers.3d")
                                    .foregroundStyle(.blue).font(.caption)
                                Text("Breakdown")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            memoryBreakdownRow(label: "App", value: systemMonitor.memoryComposition.app, color: .blue)
                            memoryBreakdownRow(label: "Wired", value: systemMonitor.memoryComposition.wired, color: .orange)
                            memoryBreakdownRow(label: "Compressed", value: systemMonitor.memoryComposition.compressed, color: .purple)
                            memoryBreakdownRow(label: "Cached", value: systemMonitor.memoryComposition.cached, color: .green)
                        }
                    }

                    // Swap usage
                    if systemMonitor.swapUsage.total > 0 {
                        Divider().opacity(0.5)
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.left.arrow.right")
                                    .foregroundStyle(.purple).font(.caption)
                                Text("Swap").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f / %.1f GB",
                                        systemMonitor.swapUsage.used,
                                        systemMonitor.swapUsage.total))
                                .font(.caption).monospacedDigit()
                                .foregroundStyle(systemMonitor.swapUsage.used > 0 ? Color.orange : Color.secondary)
                        }
                    }

                    if systemMonitor.memoryTemperature > 0 {
                        InfoRowView(
                            label: "RAM Temp",
                            value: TemperatureMonitor.formatTemperature(systemMonitor.memoryTemperature, unit: preferences.temperatureUnit, showBoth: false),
                            valueColor: temperatureColor(for: systemMonitor.memoryTemperature)
                        )
                    }

                    // Memory history sparkline
                    if !systemMonitor.memoryHistory.isEmpty {
                        Divider()
                            .opacity(0.5)
                        HStack {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .foregroundStyle(.blue)
                                .font(.caption)
                            Text("Memory Trend")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        MemorySparklineView(data: systemMonitor.memoryHistory)
                            .frame(height: 40)
                    }

                    // Top Memory Processes with enhanced display
                    if !systemMonitor.topMemoryProcesses.isEmpty {
                        Divider()
                            .opacity(0.5)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(.blue)
                                    .font(.caption)
                                Text("Top Memory Processes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                
                                let totalMemUsage = systemMonitor.topMemoryProcesses.prefix(5).reduce(0) { $0 + $1.memoryUsage }
                                Text("Total: \(String(format: "%.1f%%", totalMemUsage))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .opacity(0.7)
                                    .monospacedDigit()
                            }
                            
                            VStack(alignment: .leading, spacing: 6) {
                                if systemMonitor.initialDataLoaded {
                                    ForEach(systemMonitor.topMemoryProcesses.prefix(5)) { process in
                                        enhancedGlassProcessRowView(process: process, isCPUView: false)
                                    }
                                } else {
                                    Text("Loading...")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .center)
                                        .padding(.vertical, 10)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func networkCard() -> some View {
        EnhancedCardView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    EnhancedCardHeaderView(title: "Network Activity", icon: "network", color: .green)
                    Spacer()
                    Text(preferences.networkMonitoringMode.name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
                }
                
                if preferences.networkMonitoringMode == .interface {
                    interfaceNetworkContent()
                } else {
                    processNetworkContent()
                }
            }
        }
    }
    
    private func interfaceNetworkContent() -> some View {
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
                            .monospacedDigit()
                            .foregroundStyle(.red)
                        
                        Spacer()
                        
                        if !systemMonitor.uploadHistory.isEmpty {
                            GlassSparklineView(
                                data: systemMonitor.uploadHistory.map { $0 / 1000 },
                                lineColor: .red,
                                lineWidth: 1.5
                            )
                            .frame(width: 60, height: 25)
                        }
                    }
                }
                
                Divider()
                    .opacity(0.5)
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
                            .monospacedDigit()
                            .foregroundStyle(.blue)
                        
                        Spacer()
                        
                        if !systemMonitor.downloadHistory.isEmpty {
                            GlassSparklineView(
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
                    .opacity(0.5)
                
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Peak Speeds")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        HStack {
                            if let maxUpload = systemMonitor.uploadHistory.max() {
                                let maxUploadFormatted = NetworkFormatter.formatNetworkValue(maxUpload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                Text("↑ \(maxUploadFormatted.value) \(maxUploadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.red)
                            }
                            
                            if let maxDownload = systemMonitor.downloadHistory.max() {
                                let maxDownloadFormatted = NetworkFormatter.formatNetworkValue(maxDownload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                Text("↓ \(maxDownloadFormatted.value) \(maxDownloadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Average")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        HStack {
                            if !systemMonitor.uploadHistory.isEmpty {
                                let avgUpload = systemMonitor.uploadHistory.reduce(0, +) / Double(systemMonitor.uploadHistory.count)
                                let avgUploadFormatted = NetworkFormatter.formatNetworkValue(avgUpload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                Text("↑ \(avgUploadFormatted.value) \(avgUploadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.red)
                            }
                            
                            if !systemMonitor.downloadHistory.isEmpty {
                                let avgDownload = systemMonitor.downloadHistory.reduce(0, +) / Double(systemMonitor.downloadHistory.count)
                                let avgDownloadFormatted = NetworkFormatter.formatNetworkValue(avgDownload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                                Text("↓ \(avgDownloadFormatted.value) \(avgDownloadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
            }
            
            if preferences.selectedNetworkInterface != "All" && preferences.selectedNetworkInterface != "Combined" {
                Divider()
                    .opacity(0.5)
                
                HStack {
                    Image(systemName: "network.badge.shield.half.filled")
                        .foregroundStyle(.green)
                        .font(.caption)
                    Text("Interface: \(preferences.selectedNetworkInterface)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            
            if !systemMonitor.localIPAddress.isEmpty {
                Divider().opacity(0.5)
                HStack {
                    Image(systemName: "network")
                        .foregroundStyle(.blue)
                        .font(.subheadline)
                    Text("Local IP")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(systemMonitor.localIPAddress)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
            }

            if !externalIPManager.externalIP.isEmpty {
                Divider()
                    .opacity(0.5)
                HStack {
                    Image(systemName: "globe")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                    Text("External IP")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 6) {
                        Text(externalIPManager.flagEmoji)
                            .font(.title3)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(externalIPManager.externalIP)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                            if !externalIPManager.countryName.isEmpty {
                                Text(externalIPManager.countryName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func processNetworkContent() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if systemMonitor.topNetworkProcesses.isEmpty {
                VStack(spacing: 8) {
                    HStack {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.blue)
                            .font(.subheadline)
                        Text("Process Network Monitoring")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    
                    Text("No network processes detected. This can happen for several reasons:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("•")
                                .foregroundStyle(.secondary)
                            Text("nettop requires elevated privileges for detailed traffic data")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        HStack {
                            Text("•")
                                .foregroundStyle(.secondary)
                            Text("No active network connections at the moment")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        HStack {
                            Text("•")
                                .foregroundStyle(.secondary)
                            Text("System security restrictions")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("💡 To enable detailed process monitoring:")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.blue)
                        
                        Text("Try running: sudo nettop -P -L 1 in Terminal to see if it works with elevated privileges")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 16)
                    }
                }
            } else {
                // Top Network Processes
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "list.bullet")
                            .foregroundStyle(.green)
                            .font(.caption)
                        Text("Top Network Processes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        
                        Text("\(systemMonitor.topNetworkProcesses.count) active")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .opacity(0.7)
                    }
                    
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(systemMonitor.topNetworkProcesses.prefix(5)) { processInfo in
                            networkProcessRowView(processInfo: processInfo)
                        }
                    }
                }
                
                // Total network activity summary
                let totalBytesIn = systemMonitor.topNetworkProcesses.reduce(0) { $0 + $1.bytesIn }
                let totalBytesOut = systemMonitor.topNetworkProcesses.reduce(0) { $0 + $1.bytesOut }
                
                if totalBytesIn > 0 || totalBytesOut > 0 {
                    Divider()
                        .opacity(0.5)
                    
                    let unitType: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
                    let totalUploadFormatted = NetworkFormatter.formatNetworkValue(totalBytesOut, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                    let totalDownloadFormatted = NetworkFormatter.formatNetworkValue(totalBytesIn, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Total Activity")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            HStack {
                                Text("↑ \(totalUploadFormatted.value) \(totalUploadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.red)
                                
                                Text("↓ \(totalDownloadFormatted.value) \(totalDownloadFormatted.unit)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.blue)
                            }
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Connections")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            let totalConnections = systemMonitor.topNetworkProcesses.reduce(0) { $0 + $1.connections }
                            Text("\(totalConnections)")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.green)
                        }
                    }
                } else {
                    // Show connection-only data
                    Divider()
                        .opacity(0.5)
                    
                    HStack {
                        Image(systemName: "wifi.circle")
                            .foregroundStyle(.green)
                            .font(.caption)
                        Text("Showing active connections only (no traffic data available)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
        }
        .onAppear { systemMonitor.networkProcessesViewerDidAppear() }
        .onDisappear { systemMonitor.networkProcessesViewerDidDisappear() }
    }

    private func networkProcessRowView(processInfo: ProcessNetworkInfo) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: getProcessIcon(for: processInfo.name))
                    .foregroundStyle(getProcessIconColor(for: processInfo.name))
                    .font(.caption)
                    .frame(width: 12)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(processInfo.name)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    
                    if processInfo.connections > 1 {
                        Text("\(processInfo.connections) connections")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            Spacer()
            
            if processInfo.bytesIn > 0 || processInfo.bytesOut > 0 {
                let unitType: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
                let uploadFormatted = NetworkFormatter.formatNetworkValue(processInfo.bytesOut, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                let downloadFormatted = NetworkFormatter.formatNetworkValue(processInfo.bytesIn, unitType: unitType, autoScale: preferences.autoScaleNetwork)
                
                VStack(alignment: .trailing, spacing: 1) {
                    if processInfo.bytesOut > 0 {
                        Text("↑ \(uploadFormatted.value) \(uploadFormatted.unit)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.red)
                    }
                    
                    if processInfo.bytesIn > 0 {
                        Text("↓ \(downloadFormatted.value) \(downloadFormatted.unit)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.blue)
                    }
                }
            } else {
                Text("Active")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .liquidGlass(material: .ultraThin, cornerRadius: 6, shadowRadius: 2, shadowOpacity: 0.1)
    }
    
    private func diskCard() -> some View {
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
                            Text(String(format: "%.0f GB / %.0f GB", systemMonitor.diskUsage.total - systemMonitor.diskUsage.free, systemMonitor.diskUsage.total))
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        
                        GlassProgressView(
                            value: systemMonitor.diskUsage.total - systemMonitor.diskUsage.free,
                            total: systemMonitor.diskUsage.total,
                            color: .purple,
                            height: 8
                        )
                    }
                    
                    HStack {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 8, height: 8)
                            Text("Free")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%.0f GB", systemMonitor.diskUsage.free))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                    
                    HStack {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color.purple)
                                .frame(width: 8, height: 8)
                            Text("Used")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%.1f%% (%.0f GB)", ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100, systemMonitor.diskUsage.total - systemMonitor.diskUsage.free))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.purple)
                    }

                    if systemMonitor.diskReadRate > 0 || systemMonitor.diskWriteRate > 0 {
                        Divider().opacity(0.5)
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.mint).font(.caption)
                                Text("Read").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f MB/s", systemMonitor.diskReadRate)).font(.caption).monospacedDigit().foregroundStyle(.mint)
                        }
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.circle.fill").foregroundStyle(.orange).font(.caption)
                                Text("Write").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f MB/s", systemMonitor.diskWriteRate)).font(.caption).monospacedDigit().foregroundStyle(.orange)
                        }
                    }

                    // Top Disk I/O Processes
                    if !systemMonitor.topDiskProcesses.isEmpty {
                        Divider().opacity(0.5)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "list.bullet")
                                    .foregroundStyle(.purple).font(.caption)
                                Text("Top Disk I/O")
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(systemMonitor.topDiskProcesses.prefix(5)) { proc in
                                    diskProcessRowView(proc: proc)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func diskProcessRowView(proc: ProcessDiskInfo) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: getProcessIcon(for: proc.name))
                    .foregroundStyle(getProcessIconColor(for: proc.name))
                    .font(.caption).frame(width: 12)
                Text(proc.name)
                    .font(.caption).lineLimit(1).truncationMode(.tail)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                if proc.bytesRead > 0 {
                    Text(String(format: "R: %.1f MB/s", proc.bytesRead / 1_000_000))
                        .font(.caption2).monospacedDigit().foregroundStyle(.mint)
                }
                if proc.bytesWritten > 0 {
                    Text(String(format: "W: %.1f MB/s", proc.bytesWritten / 1_000_000))
                        .font(.caption2).monospacedDigit().foregroundStyle(.orange)
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .liquidGlass(material: .ultraThin, cornerRadius: 6, shadowRadius: 2, shadowOpacity: 0.1)
    }

    private func powerConsumptionCard() -> some View {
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
                                .font(.caption)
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
                                    .foregroundStyle(.yellow)
                                    .font(.subheadline)
                                Text("Total System")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.0f W", systemMonitor.powerConsumptionInfo.totalSystemPower))
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                                    .foregroundStyle(.yellow)
                            }
                        }

                        if systemMonitor.powerConsumptionInfo.cpuPower > 0 {
                            InfoRowView(label: "CPU", value: String(format: "%.0f W", systemMonitor.powerConsumptionInfo.cpuPower), valueColor: .orange)
                        }

                        if systemMonitor.powerConsumptionInfo.gpuPower > 0 {
                            InfoRowView(label: "GPU", value: String(format: "%.0f W", systemMonitor.powerConsumptionInfo.gpuPower), valueColor: .blue)
                        }

                        if systemMonitor.ssdTemperature > 0 {
                            InfoRowView(
                                label: "SSD Temp",
                                value: TemperatureMonitor.formatTemperature(systemMonitor.ssdTemperature, unit: preferences.temperatureUnit, showBoth: false),
                                valueColor: temperatureColor(for: systemMonitor.ssdTemperature)
                            )
                        }

                        if systemMonitor.dcInPower > 0 {
                            InfoRowView(label: "Wall Power", value: String(format: "%.0f W", systemMonitor.dcInPower), valueColor: .green)
                        }

                        let adapter = systemMonitor.powerConsumptionInfo.adapterInfo
                        if adapter.isConnected && adapter.wattage > 0 {
                            Divider().opacity(0.5)
                            HStack {
                                Image(systemName: "powerplug.fill")
                                    .foregroundStyle(.green)
                                    .font(.subheadline)
                                Text("Adapter")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("\(adapter.wattage)W \(adapter.type)")
                                        .font(.subheadline)
                                        .fontWeight(.semibold)
                                    if adapter.model != "Unknown" && !adapter.model.isEmpty {
                                        Text(adapter.model)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                }
                            }
                        }

                        if !systemMonitor.powerHistory.isEmpty {
                            Divider().opacity(0.5)
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .foregroundStyle(.yellow)
                                    .font(.caption)
                                Text("Power Trend")
                                    .font(.caption)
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
            }
        }
    }
    
    private func batteryCard() -> some View {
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
                                .monospacedDigit()
                        }
                        
                        GlassProgressView(
                            value: systemMonitor.batteryInfo.chargeLevel,
                            total: 100,
                            color: batteryChargeColor(for: systemMonitor.batteryInfo.chargeLevel),
                            height: 8
                        )
                    }
                    
                    InfoRowView(label: "Cycle Count", value: "\(systemMonitor.batteryInfo.cycleCount)")
                    InfoRowView(label: "Time Remaining", value: formatTime(systemMonitor.batteryInfo.timeRemaining))
                    InfoRowView(label: "Max Capacity", value: "\(systemMonitor.batteryInfo.maxCapacity)%")

                    let battAmps = systemMonitor.batteryInfo.amperage
                    let battVolts = systemMonitor.batteryInfo.voltage
                    if battAmps != 0 && battVolts > 0 {
                        let battWatts = battAmps * battVolts / 1_000_000
                        InfoRowView(
                            label: battWatts < 0 ? "Discharging" : "Charging",
                            value: String(format: "%.1f W", abs(battWatts)),
                            valueColor: battWatts < 0 ? .orange : .green
                        )
                    }

                    if systemMonitor.batteryInfo.health != "Unknown" {
                        InfoRowView(label: "Health", value: systemMonitor.batteryInfo.health)
                    }

                    let battTemp = systemMonitor.batteryInfo.temperature
                    if battTemp > 0 && battTemp < 100 {
                        InfoRowView(
                            label: "Temperature",
                            value: TemperatureMonitor.formatTemperature(battTemp, unit: preferences.temperatureUnit, showBoth: false),
                            valueColor: temperatureColor(for: battTemp)
                        )
                    }
                }
            }
        }
    }

    private func upsCard() -> some View {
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
                                    .monospacedDigit()
                            }
                            
                            GlassProgressView(
                                value: systemMonitor.upsInfo.chargeLevel,
                                total: 100,
                                color: upsChargeColor(for: systemMonitor.upsInfo.chargeLevel),
                                height: 8
                            )
                        }
                        
                        InfoRowView(label: "Name", value: systemMonitor.upsInfo.name)
                        
                        if systemMonitor.upsInfo.timeRemaining > 0 {
                            InfoRowView(label: "Time Remaining", value: formatTime(systemMonitor.upsInfo.timeRemaining))
                        }
                        
                        InfoRowView(label: "Power Source", value: systemMonitor.upsInfo.powerSource.isEmpty ? "AC Power" : systemMonitor.upsInfo.powerSource, 
                                   valueColor: getPowerSourceColor(for: systemMonitor.upsInfo.powerSource))
                        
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
                        InfoRowView(label: "Power Source", value: systemMonitor.upsInfo.powerSource.isEmpty ? "AC Power" : systemMonitor.upsInfo.powerSource, 
                                   valueColor: getPowerSourceColor(for: systemMonitor.upsInfo.powerSource))
                        
                        if !systemMonitor.upsInfo.name.isEmpty && systemMonitor.upsInfo.name != "Unknown" {
                            InfoRowView(label: "Device", value: systemMonitor.upsInfo.name)
                        }
                    }
                }
            }
        }
    }
    
    private func wifiCard() -> some View {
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
                            Text("Network")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(wifiManager.wifiInfo.networkName)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                        }
                        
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
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Signal Quality")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(wifiManager.getSignalStrengthDescription())
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength))
                            }
                            
                            GlassProgressView(
                                value: Double(wifiManager.getSignalStrengthPercentage()),
                                total: 100,
                                color: getSignalStrengthColor(for: wifiManager.wifiInfo.signalStrength),
                                height: 8
                            )
                        }
                        
                        InfoRowView(
                            label: "Security",
                            value: wifiManager.wifiInfo.securityType,
                            valueColor: getSecurityColor(for: wifiManager.wifiInfo.securityType)
                        )

                        if wifiManager.wifiInfo.channel > 0 {
                            InfoRowView(label: "Channel", value: "\(wifiManager.wifiInfo.channel)")
                        }
                        if !wifiManager.wifiInfo.band.isEmpty {
                            InfoRowView(label: "Band", value: wifiManager.wifiInfo.band)
                        }
                        if wifiManager.wifiInfo.linkSpeedMbps > 0 {
                            InfoRowView(label: "Speed", value: wifiManager.formattedLinkSpeed())
                        }
                        if !wifiManager.wifiInfo.wifiStandard.isEmpty {
                            InfoRowView(label: "Standard", value: wifiManager.wifiInfo.wifiStandard)
                        }
                        if !wifiManager.wifiInfo.channelWidth.isEmpty {
                            InfoRowView(label: "Channel Width", value: wifiManager.wifiInfo.channelWidth)
                        }
                        if !wifiManager.wifiInfo.bssid.isEmpty {
                            InfoRowView(label: "Access Point", value: wifiManager.wifiInfo.bssid)
                        }

                    } else if !wifiManager.wifiInfo.hasPermission {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .font(.subheadline)
                                Text("Permission Required")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.orange)
                            }
                            
                            Text("WiFi information requires additional system permissions to access network details.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            
                            if let errorMessage = wifiManager.wifiInfo.errorMessage {
                                Text(errorMessage)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .italic()
                            }
                        }
                        
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "wifi.slash")
                                    .foregroundStyle(.secondary)
                                    .font(.subheadline)
                                Text("Not Connected")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Text("Connect to a WiFi network to see detailed information.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Divider()
                        .opacity(0.5)
                    
                    HStack {
                        GlassButton(action: {
                            wifiManager.refreshWiFiInfo()
                        }, material: .ultraThin) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.caption)
                                Text("Refresh")
                                    .font(.caption)
                            }
                        }
                        .foregroundStyle(.blue)
                        
                        Spacer()
                        
                        Text("Status: \(wifiManager.wifiInfo.hasPermission ? "Active" : "Limited")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func memoryBreakdownRow(label: String, value: Double, color: Color) -> some View {
        HStack {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(String(format: "%.1f GB", value))
                .font(.caption).monospacedDigit().foregroundStyle(color)
        }
    }

    private func enhancedGlassProcessRowView(process: SystemProcessInfo, isCPUView: Bool) -> some View {
        StatsProcessRow(process: process, isCPUView: isCPUView, glassStyle: true)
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
    
    private func temperatureColor(for celsius: Double) -> Color {
        systemMonitor.thermalProfile.temperatureColor(celsius)
    }
    
    private func showMacmonInstallation() {
        let alert = NSAlert()
        alert.messageText = "Install macmon for Accurate Temperature"
        alert.informativeText = TemperatureMonitor.getInstallationInstructions()
        alert.addButton(withTitle: "Copy Command")
        alert.addButton(withTitle: "Cancel")
        
        if alert.runModal() == .alertFirstButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("brew install macmon", forType: .string)
        }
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
}