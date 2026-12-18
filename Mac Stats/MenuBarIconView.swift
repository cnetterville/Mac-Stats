//
//  MenuBarIconView.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI

struct MenuBarIconView: View {
    @Environment(SystemMonitor.self) private var systemMonitor
    @EnvironmentObject var preferences: PreferencesManager

    /// True when the menu bar itself is light, so text must be dark to stay readable.
    var isLightBar = false

    /// Which of the visible stats to show when the display mode is `.rotating`.
    var rotationIndex = 0

    private var neutral: Color { isLightBar ? .black : .white }
    private var warning: Color { isLightBar ? Color(red: 0.72, green: 0.5, blue: 0) : .yellow }

    // The thermal-profile colors are tuned for a dark bar (.white / .yellow); remap them.
    private func adapt(_ color: Color) -> Color {
        if color == .white { return neutral }
        if color == .yellow { return warning }
        return color
    }

    // MARK: Color mode

    /// Color for a value's text under the user's color mode.
    private func valueColor(_ color: Color) -> Color {
        preferences.menuBarColorMode == .monochrome ? neutral : color
    }

    /// Color for a mini chart under the user's color mode.
    private func chartColor(_ color: Color) -> Color {
        switch preferences.menuBarColorMode {
        case .status:     return color
        case .accent:     return Color(nsColor: .controlAccentColor)
        case .monochrome: return neutral
        }
    }

    private let compactFont = Font.system(size: 10, weight: .regular, design: .monospaced)
    /// Values: the system face with fixed-width digits (set on the whole item), heavier than the label.
    private let dataFont = Font.system(size: 12, weight: .semibold)
    private let networkFont = Font.system(size: 11, weight: .medium)
    /// The small caption above a value: bold, spaced capitals in a quieter shade.
    private let labelFont = Font.system(size: 9, weight: .bold)

    /// Width of the label-over-value column. Fixed, so a value changing from 9%
    /// to 10% doesn't move the chart beside it or the items to its left.
    static let percentColumnWidth: CGFloat = 32
    static let readingColumnWidth: CGFloat = 36
    /// Room for a network name of about ten characters; longer names are cut short.
    static let wifiColumnWidth: CGFloat = 68
    /// One remote Mac: room for a short name over its CPU use.
    static let remoteMacColumnWidth: CGFloat = 64

    /// Width of the single gauge shown in `.compact` display mode.
    static let compactWidth: CGFloat = 22

    /// Line and bar charts: 2pt of padding each side leaves a 30pt plot, one
    /// point per sample of the 30-sample history, so both styles show the same
    /// span of time. 16pt tall is the standard menu bar icon height.
    static let trendChartSize = CGSize(width: 34, height: 16)
    static let ringChartSize: CGFloat = 16

    /// Width of a mini chart: rings are square, line and bar charts are wide.
    static func chartWidth(preferences: PreferencesManager) -> CGFloat {
        preferences.menuBarChartStyle == .ring ? ringChartSize : trendChartSize.width
    }

    /// Width reserved for a network rate: the longest auto-scaled form, "999.9KB/s",
    /// in the 11pt monospaced network font. Fixed so the menu bar items to the
    /// left of Mac Stats don't shift as the rate changes.
    static let networkValueWidth: CGFloat = 60

    /// Width of a stat's slot in the menu bar.
    static func slotWidth(_ stat: MenuBarStatID, preferences: PreferencesManager) -> CGFloat {
        // 4pt gap between the value and its chart
        let chart = chartWidth(preferences: preferences) + 4
        let percent = percentColumnWidth
        let reading = readingColumnWidth
        switch stat {
        case .cpu:      return percent + (preferences.showMenuBarCPUChart ? chart : 0)
        case .memory:   return percent + (preferences.showMenuBarMemChart ? chart : 0)
        case .disk:     return percent + (preferences.showMenuBarDiskChart ? chart : 0)
        case .network:  return 11 + networkValueWidth + (preferences.showMenuBarNetworkChart ? chart : 0)
        case .uptime:   return 40
        case .power:    return reading + (preferences.showMenuBarPowerChart ? chart : 0)
        case .cpuTemp:  return reading + (preferences.showMenuBarTempChart ? chart : 0)
        case .fanSpeed: return reading + (preferences.showMenuBarFanChart ? chart : 0)
        case .battery:  return reading
        case .wifi:     return wifiColumnWidth
        case .remoteMac: return preferences.menuBarRemoteMacName.isEmpty ? readingColumnWidth : remoteMacColumnWidth
        }
    }

    static func isEnabled(_ stat: MenuBarStatID, preferences: PreferencesManager) -> Bool {
        switch stat {
        case .cpu:      return preferences.showMenuBarCPU
        case .memory:   return preferences.showMenuBarMemory
        case .disk:     return preferences.showMenuBarDisk
        case .network:  return preferences.showMenuBarNetwork
        case .uptime:   return preferences.showMenuBarUptime
        case .power:    return preferences.showMenuBarPower
        case .cpuTemp:  return preferences.showMenuBarCPUTemp
        case .fanSpeed: return preferences.showMenuBarFanSpeed
        case .battery:  return preferences.showMenuBarBattery
        case .wifi:     return preferences.showMenuBarWiFi
        case .remoteMac: return preferences.showMenuBarRemoteMac
        }
    }

    /// Estimated total menu bar item width for the enabled stats, including padding.
    static func estimatedWidth(preferences: PreferencesManager) -> CGFloat {
        let enabled = preferences.menuBarStatOrder.filter { isEnabled($0, preferences: preferences) }
        let widths = enabled.map { slotWidth($0, preferences: preferences) + 4 }
        switch preferences.menuBarDisplayMode {
        case .all:      return widths.reduce(0, +)
        case .rotating: return widths.max() ?? 0
        case .compact:  return compactWidth + 4
        }
    }

    private let compactSpacing: CGFloat = -3 // Reduced from -4 to -3

    var body: some View {
        Group {
            if preferences.menuBarDisplayMode == .compact {
                compactGaugeView()
            } else if enabledStats.isEmpty {
                Text("Mac Stats")
                    .font(compactFont)
            } else if visibleStats.isEmpty {
                // Every enabled stat is waiting for its warning level: all is well.
                compactGaugeView()
            } else if preferences.menuBarDisplayMode == .rotating {
                rotatingStatView()
            } else {
                enabledStatsView()
            }
        }
        .foregroundStyle(neutral)
        .frame(height: 22)
        .fixedSize(horizontal: true, vertical: false)
        .monospacedDigit()
    }

    private var enabledStats: [MenuBarStatID] {
        preferences.menuBarStatOrder.filter { Self.isEnabled($0, preferences: preferences) }
    }

    /// Enabled stats, minus any set to appear only once they reach their warning level.
    private var visibleStats: [MenuBarStatID] {
        enabledStats.filter { stat in
            guard preferences.menuBarOnlyWhenHigh.contains(stat),
                  PreferencesManager.supportsOnlyWhenHigh(stat) else { return true }
            return (status(of: stat) ?? .normal) >= .warning
        }
    }

    // MARK: Status

    private var memoryPercent: Double {
        systemMonitor.memoryUsage.total > 0
            ? systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100 : 0
    }

    private var diskPercent: Double {
        systemMonitor.diskUsage.total > 0
            ? (systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total * 100 : 0
    }

    private var currentWatts: Double {
        systemMonitor.dcInPower > 0 ? systemMonitor.dcInPower : systemMonitor.powerConsumptionInfo.totalSystemPower
    }

    /// Memory status: by percent used, or by the system's memory pressure when the
    /// user prefers it. macOS keeps memory full on purpose, so pressure is the
    /// better sign that the Mac is actually short of it.
    private var memoryStatus: StatStatus {
        guard preferences.menuBarMemoryByPressure else {
            return StatColorScale.status(memoryPercent, preferences.thresholds.memory)
        }
        switch systemMonitor.memoryPressure {
        case .normal:   return .normal
        case .warning:  return .warning
        case .critical: return .critical
        }
    }

    private var temperatureStatus: StatStatus {
        let profile = systemMonitor.thermalProfile
        let temp = systemMonitor.cpuTemperature
        return temp >= profile.tempOrange ? .critical : temp >= profile.tempYellow ? .warning : .normal
    }

    /// Status of a stat that has one; nil for network, uptime, and battery.
    private func status(of stat: MenuBarStatID) -> StatStatus? {
        switch stat {
        case .cpu:      return StatColorScale.status(systemMonitor.cpuUsage, preferences.thresholds.cpu)
        case .memory:   return memoryStatus
        case .disk:     return StatColorScale.status(diskPercent, preferences.thresholds.disk)
        case .cpuTemp, .fanSpeed: return temperatureStatus
        case .power:
            let profile = systemMonitor.thermalProfile
            return currentWatts >= profile.powerOrange ? .critical : currentWatts >= profile.powerYellow ? .warning : .normal
        case .network, .uptime, .battery, .wifi, .remoteMac: return nil
        }
    }

    private func color(for status: StatStatus) -> Color {
        switch status {
        case .normal:   return neutral
        case .warning:  return warning
        case .critical: return .red
        }
    }

    @ViewBuilder
    private func statView(for stat: MenuBarStatID) -> some View {
        switch stat {
        case .cpu:      cpuStatView()
        case .memory:   memoryStatView()
        case .disk:     diskStatView()
        case .network:  networkStatCompactView()
        case .uptime:   uptimeStatView()
        case .power:    powerStatView()
        case .cpuTemp:  cpuTempStatView()
        case .fanSpeed: fanStatView()
        case .battery:  batteryStatView()
        case .wifi:     wifiStatView()
        case .remoteMac: remoteMacStatView()
        }
    }

    private func enabledStatsView() -> some View {
        let stats = visibleStats
        return HStack(alignment: .center, spacing: 0) {
            ForEach(stats, id: \.self) { stat in
                statView(for: stat).padding(.horizontal, 2)
            }
        }
        .monospacedDigit()
    }

    /// One stat at a time. The item is held at the widest slot's width so the
    /// menu bar items to its left don't shift every time it rotates.
    private func rotatingStatView() -> some View {
        let stats = visibleStats
        let stat = stats[rotationIndex % stats.count]
        let width = stats.map { Self.slotWidth($0, preferences: preferences) }.max() ?? 0
        return statView(for: stat)
            .frame(width: width)
            .padding(.horizontal, 2)
    }

    // MARK: Compact gauge

    /// Worst status across the core metrics, so the single icon still turns
    /// yellow or red when anything needs attention.
    private var overallStatus: StatStatus {
        var levels: [StatStatus] = [status(of: .cpu) ?? .normal, temperatureStatus]
        if systemMonitor.memoryUsage.total > 0 { levels.append(memoryStatus) }
        if systemMonitor.diskUsage.total > 0 { levels.append(status(of: .disk) ?? .normal) }

        let battery = systemMonitor.batteryInfo
        if battery.present && !battery.isPluggedIn {
            levels.append(battery.chargeLevel < 20 ? .critical : battery.chargeLevel < 40 ? .warning : .normal)
        }
        return levels.max() ?? .normal
    }

    /// A gauge whose needle tracks CPU load and whose color is the worst status of any metric.
    @ViewBuilder
    private func compactGaugeView() -> some View {
        let cpu = systemMonitor.cpuUsage
        let symbol: String = switch cpu {
        case ..<17: "gauge.with.dots.needle.0percent"
        case ..<42: "gauge.with.dots.needle.33percent"
        case ..<58: "gauge.with.dots.needle.50percent"
        case ..<84: "gauge.with.dots.needle.67percent"
        default:    "gauge.with.dots.needle.100percent"
        }
        let color = color(for: overallStatus)
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(valueColor(color))
            .frame(width: Self.compactWidth)
    }

    // MARK: Labels and charts

    /// The small caption above a value, as text ("CPU") or an SF Symbol, in a
    /// quieter shade than the value so the number is what the eye lands on.
    private func statLabel(_ text: String, symbol: String) -> some View {
        Group {
            switch preferences.menuBarLabelStyle {
            case .text:
                Text(text)
                    .font(labelFont)
                    .tracking(0.6)
                    .frame(height: 11)
            case .symbols:
                // Fixed to the text label's line height so values sit at the same baseline in both styles.
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
                    .frame(height: 11)
            }
        }
        .foregroundStyle(neutral.opacity(isLightBar ? 0.6 : 0.65))
    }

    private func formatCompactUptime(_ uptime: TimeInterval) -> String {
        let totalSeconds = Int(uptime)
        let days = totalSeconds / (24 * 3600)
        let hours = (totalSeconds % (24 * 3600)) / 3600
        let minutes = (totalSeconds % 3600) / 60

        // At most 5 characters in the common case so it fits the slot at full size.
        if days > 0 {
            return "\(days)d\(hours)h"
        } else if hours > 0 {
            return String(format: "%dh%02d", hours, minutes)
        } else {
            return "\(minutes)m"
        }
    }

    @ViewBuilder
    private func uptimeStatView() -> some View {
        VStack(alignment: .leading, spacing: compactSpacing) {
            statLabel("UP", symbol: "clock")
            Text(formatCompactUptime(systemMonitor.systemInfo.uptime))
                .font(dataFont)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(width: Self.slotWidth(.uptime, preferences: preferences), alignment: .leading)
        .monospacedDigit()
    }

    // Zooms the chart into the data's actual range so low activity is still
    // visible, while enforcing a minimum span so idle noise isn't amplified
    // into full-height swings. Lower bound never goes negative.
    private func autoDomain(for data: [Double], minSpan: Double) -> (min: Double, max: Double) {
        guard let lo = data.min(), let hi = data.max() else { return (0, minSpan) }
        let span = max((hi - lo) * 1.15, minSpan)
        let lower = max(0, (hi + lo) / 2 - span / 2)
        return (lower, lower + span)
    }

    /// Renders the mini chart in the user's chosen style. Line and bar charts plot
    /// `data`; the ring shows only the current value as `fraction` of its full scale.
    @ViewBuilder
    private func menuBarChart(data: [Double], color: Color, minSpan: Double, fraction: Double) -> some View {
        let color = chartColor(color)
        switch preferences.menuBarChartStyle {
        case .line, .bars:
            let domain = autoDomain(for: data, minSpan: minSpan)
            Group {
                if preferences.menuBarChartStyle == .line {
                    SparklineView(data: data, lineColor: color, lineWidth: 1.25,
                                  fixedMin: domain.min, fixedMax: domain.max,
                                  showsArea: false, endPointSize: 7)
                } else {
                    BarHistogramView(data: data, barColor: color,
                                     fixedMin: domain.min, fixedMax: domain.max)
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
            .padding(.bottom, 1)
            .frame(width: Self.trendChartSize.width, height: Self.trendChartSize.height)
            // No box: the chart stands on a hairline baseline, like a printed sparkline.
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(neutral.opacity(0.25))
                    .frame(height: 1)
            }
        case .ring:
            ZStack {
                Circle()
                    .stroke(neutral.opacity(0.2), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: min(max(fraction, 0), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(1.5)
            .frame(width: Self.ringChartSize, height: Self.ringChartSize)
        }
    }

    @ViewBuilder
    private func cpuStatView() -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("CPU", symbol: "cpu")
                Text(Self.percentText(systemMonitor.cpuUsage))
                    .font(dataFont)
                    .foregroundStyle(valueColor(cpuUsageColor()))
            }
            .frame(width: Self.percentColumnWidth, alignment: .leading)
            if preferences.showMenuBarCPUChart {
                menuBarChart(data: systemMonitor.cpuHistory, color: cpuUsageColor(),
                             minSpan: 15, fraction: systemMonitor.cpuUsage / 100)
            }
        }
        .frame(width: Self.slotWidth(.cpu, preferences: preferences))
        .monospacedDigit()
    }

    /// A whole percentage. Its column has a fixed width, so it needs no padding.
    static func percentText(_ percent: Double) -> String {
        String(format: "%.0f%%", percent)
    }

    private func cpuUsageColor() -> Color {
        color(for: status(of: .cpu) ?? .normal)
    }

    @ViewBuilder
    private func memoryStatView() -> some View {
        let memPct = memoryPercent
        let color = color(for: memoryStatus)
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("MEM", symbol: "memorychip")
                Text(Self.percentText(memPct))
                    .font(dataFont)
                    .foregroundStyle(valueColor(color))
            }
            .frame(width: Self.percentColumnWidth, alignment: .leading)
            if preferences.showMenuBarMemChart {
                menuBarChart(data: systemMonitor.memoryHistory, color: color,
                             minSpan: 10, fraction: memPct / 100)
            }
        }
        .frame(width: Self.slotWidth(.memory, preferences: preferences))
        .monospacedDigit()
    }

    @ViewBuilder
    private func diskStatView() -> some View {
        let used = diskPercent
        let color = color(for: status(of: .disk) ?? .normal)
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("DSK", symbol: "internaldrive")
                Text(Self.percentText(used))
                    .font(dataFont)
                    .foregroundStyle(valueColor(color))
            }
            .frame(width: Self.percentColumnWidth, alignment: .leading)
            if preferences.showMenuBarDiskChart {
                // Line and bars plot read + write activity (MB/s); the ring shows space used.
                let activity = zip(systemMonitor.diskReadHistory, systemMonitor.diskWriteHistory).map { $0 + $1 }
                menuBarChart(data: activity, color: isLightBar ? .teal : .mint,
                             minSpan: 2, fraction: used / 100)
            }
        }
        .frame(width: Self.slotWidth(.disk, preferences: preferences))
        .monospacedDigit()
    }

    @ViewBuilder
    private func networkStatCompactView() -> some View {
        let unitType: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
        let uploadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
        let downloadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: unitType, autoScale: preferences.autoScaleNetwork)

        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                networkRateRow(symbol: "arrow.up", color: .red, text: "\(uploadFormatted.value)\(uploadFormatted.unit)")
                networkRateRow(symbol: "arrow.down", color: .blue, text: "\(downloadFormatted.value)\(downloadFormatted.unit)")
            }
            if preferences.showMenuBarNetworkChart {
                // Combined download + upload in bytes/s; the ring fills against the recent peak.
                let total = zip(systemMonitor.downloadHistory, systemMonitor.uploadHistory).map { $0 + $1 }
                let now = systemMonitor.networkUsage.download + systemMonitor.networkUsage.upload
                menuBarChart(data: total, color: isLightBar ? .blue : .cyan,
                             minSpan: 100_000, fraction: now / max(total.max() ?? 0, 100_000))
            }
        }
        .frame(width: Self.slotWidth(.network, preferences: preferences))
        .monospacedDigit()
    }

    /// One direction's rate, right-aligned in a fixed width so the slot never resizes.
    private func networkRateRow(symbol: String, color: Color, text: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .foregroundStyle(valueColor(color))
                .font(.system(size: 8, weight: .semibold))
                .frame(width: 9, alignment: .center)
            Text(text)
                .font(networkFont)
                .lineLimit(1)
                // Without auto-scaling a rate can run longer than the slot; shrink rather than clip.
                .minimumScaleFactor(0.6)
                .frame(width: Self.networkValueWidth, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func powerStatView() -> some View {
        let watts = currentWatts
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("PWR", symbol: "bolt.fill")
                Text(String(format: "%.0fW", watts))
                    .font(dataFont)
                    .foregroundStyle(valueColor(powerColor(for: watts)))
            }
            .frame(width: Self.readingColumnWidth, alignment: .leading)
            if preferences.showMenuBarPowerChart {
                // Ring is full at this Mac's "near limit" power threshold.
                menuBarChart(data: systemMonitor.powerHistory, color: powerColor(for: watts),
                             minSpan: 10, fraction: watts / systemMonitor.thermalProfile.powerRed)
            }
        }
        .frame(width: Self.slotWidth(.power, preferences: preferences))
        .monospacedDigit()
    }

    @ViewBuilder
    private func cpuTempStatView() -> some View {
        let temp = systemMonitor.cpuTemperature
        let value = preferences.temperatureUnit == .fahrenheit
            ? TemperatureMonitor.celsiusToFahrenheit(temp) : temp
        let unit  = preferences.temperatureUnit == .fahrenheit ? "°F" : "°C"
        // Build display history in the current unit
        let tempHistory: [Double] = preferences.temperatureUnit == .fahrenheit
            ? systemMonitor.cpuTemperatureHistory.map { TemperatureMonitor.celsiusToFahrenheit($0) }
            : systemMonitor.cpuTemperatureHistory
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("TMP", symbol: "thermometer.medium")
                Text(String(format: "%.0f%@", value, unit))
                    .font(dataFont)
                    .foregroundStyle(valueColor(tempColor(for: temp)))
            }
            .frame(width: Self.readingColumnWidth, alignment: .leading)
            if preferences.showMenuBarTempChart {
                // Ring is full at this Mac's critical temperature.
                menuBarChart(data: tempHistory, color: tempColor(for: temp),
                             minSpan: 8, fraction: temp / systemMonitor.thermalProfile.tempRed)
            }
        }
        .frame(width: Self.slotWidth(.cpuTemp, preferences: preferences))
        .monospacedDigit()
    }

    @ViewBuilder
    private func fanStatView() -> some View {
        let fan = systemMonitor.fanInfo
        let maxRPM = fan.maxRPM > 0 ? fan.maxRPM : max(systemMonitor.fanHistory.max() ?? 0, 1)
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compactSpacing) {
                statLabel("FAN", symbol: "fanblades.fill")
                Text(fan.isEstimate ? "---" : formatRPM(fan.rpm))
                    .font(dataFont)
            }
            .frame(width: Self.readingColumnWidth, alignment: .leading)
            if preferences.showMenuBarFanChart {
                menuBarChart(data: systemMonitor.fanHistory, color: isLightBar ? .teal : .cyan,
                             minSpan: 500, fraction: fan.rpm / maxRPM)
            }
        }
        .frame(width: Self.slotWidth(.fanSpeed, preferences: preferences))
        .monospacedDigit()
    }

    /// The Wi-Fi network over its signal bars, like the other stats' label over value.
    /// Without Location access macOS hides the name, so the signal in dBm stands in.
    @ViewBuilder
    private func wifiStatView() -> some View {
        let link = WiFiLink.current()
        let status: StatStatus = link.rssi <= -80 ? .critical : link.rssi <= -70 ? .warning : .normal
        let tint = link.isConnected ? color(for: status) : neutral.opacity(0.65)
        VStack(alignment: .leading, spacing: compactSpacing) {
            HStack(spacing: 3) {
                if preferences.menuBarLabelStyle == .text {
                    Text("WI-FI")
                        .font(labelFont)
                        .tracking(0.6)
                        .foregroundStyle(neutral.opacity(isLightBar ? 0.6 : 0.65))
                }
                Image(systemName: link.isConnected ? "wifi" : "wifi.slash", variableValue: link.quality)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(link.isConnected ? valueColor(tint) : neutral.opacity(0.65))
            }
            .frame(height: 11)
            Text(wifiValue(link))
                .font(dataFont)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(link.isConnected ? valueColor(tint) : neutral.opacity(0.65))
        }
        .frame(width: Self.slotWidth(.wifi, preferences: preferences), alignment: .leading)
    }

    private func wifiValue(_ link: WiFiLink) -> String {
        guard link.isPoweredOn else { return "Off" }
        guard link.isConnected else { return "None" }
        if let ssid = link.ssid, !ssid.isEmpty { return ssid }
        return "\(link.rssi) dBm"
    }

    /// One chosen remote Mac's CPU use under its name, or how many remote Macs
    /// are answering ("2/2") when none is chosen.
    @ViewBuilder
    private func remoteMacStatView() -> some View {
        let peers = PeerStatsService.shared.browser.peers
        let name = preferences.menuBarRemoteMacName
        let dim = neutral.opacity(0.65)
        VStack(alignment: .leading, spacing: compactSpacing) {
            if name.isEmpty {
                let up = peers.filter(\.isResponding).count
                statLabel("MACS", symbol: "desktopcomputer")
                Text(peers.isEmpty ? "–" : "\(up)/\(peers.count)")
                    .font(dataFont)
                    .foregroundStyle(peers.isEmpty ? dim : valueColor(color(for: up < peers.count ? .warning : .normal)))
            } else {
                let peer = peers.first { $0.displayName == name }
                statLabel(name.uppercased(), symbol: "desktopcomputer")
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let peer, peer.isResponding, let stats = peer.stats {
                    Text(Self.percentText(stats.cpu))
                        .font(dataFont)
                        .foregroundStyle(valueColor(color(for: StatColorScale.status(stats.cpu, preferences.thresholds.cpu))))
                } else {
                    Text(peer == nil ? "–" : "Down")
                        .font(dataFont)
                        .foregroundStyle(peer == nil ? dim : valueColor(color(for: .warning)))
                }
            }
        }
        .frame(width: Self.slotWidth(.remoteMac, preferences: preferences), alignment: .leading)
        .monospacedDigit()
    }

    private func formatRPM(_ rpm: Double) -> String {
        rpm >= 1000 ? String(format: "%.1fk", rpm / 1000) : String(format: "%.0f", rpm)
    }

    /// Smart slot: shows battery level when running on battery,
    /// switches to current power draw when plugged in / charging.
    /// On desktops (no battery), always shows wattage.
    @ViewBuilder
    private func batteryStatView() -> some View {
        let battery = systemMonitor.batteryInfo
        let showsBattery = battery.present && !battery.isPluggedIn
        VStack(alignment: .leading, spacing: compactSpacing) {
            if showsBattery {
                statLabel("BAT", symbol: batterySymbol(battery.chargeLevel))
                Text(Self.percentText(battery.chargeLevel))
                    .font(dataFont)
                    .foregroundStyle(valueColor(batteryLevelColor(battery.chargeLevel)))
            } else {
                let watts = systemMonitor.dcInPower > 0
                    ? systemMonitor.dcInPower
                    : systemMonitor.powerConsumptionInfo.totalSystemPower
                statLabel("PWR", symbol: "powerplug.fill")
                Text(String(format: "%.0fW", watts))
                    .font(dataFont)
                    .foregroundStyle(valueColor(powerColor(for: watts)))
            }
        }
        .frame(width: Self.slotWidth(.battery, preferences: preferences), alignment: .leading)
        .monospacedDigit()
    }

    private func batterySymbol(_ pct: Double) -> String {
        switch pct {
        case ..<12.5: return "battery.0percent"
        case ..<37.5: return "battery.25percent"
        case ..<62.5: return "battery.50percent"
        case ..<87.5: return "battery.75percent"
        default:      return "battery.100percent"
        }
    }

    private func batteryLevelColor(_ pct: Double) -> Color {
        switch pct {
        case ..<20:   return .red
        case 20..<40: return .orange
        default:      return neutral
        }
    }

    private func powerColor(for watts: Double) -> Color {
        adapt(systemMonitor.thermalProfile.menuBarPowerColor(watts))
    }

    private func tempColor(for celsius: Double) -> Color {
        adapt(systemMonitor.thermalProfile.menuBarTemperatureColor(celsius))
    }
}
