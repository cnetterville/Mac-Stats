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
    private let dataFont = Font.system(size: 12, weight: .regular, design: .monospaced)
    private let networkFont = Font.system(size: 11, weight: .regular, design: .monospaced)

    /// Width of the single gauge shown in `.compact` display mode.
    static let compactWidth: CGFloat = 22

    /// Width of a mini chart: rings are square, line and bar charts are wide.
    static func chartWidth(preferences: PreferencesManager) -> CGFloat {
        preferences.menuBarChartStyle == .ring ? 16 : 28
    }

    /// Width of a stat's slot in the menu bar. The network slot sizes to its content, so 56 is an estimate.
    static func slotWidth(_ stat: MenuBarStatID, preferences: PreferencesManager) -> CGFloat {
        // 3pt gap between the value and its chart
        let chart = chartWidth(preferences: preferences) + 3
        switch stat {
        case .cpu:      return 35 + (preferences.showMenuBarCPUChart ? chart : 0)
        case .memory:   return 35 + (preferences.showMenuBarMemChart ? chart : 0)
        case .disk:     return 35
        case .network:  return 56
        case .uptime:   return 42
        case .power:    return 42 + (preferences.showMenuBarPowerChart ? chart : 0)
        case .cpuTemp:  return 42 + (preferences.showMenuBarTempChart ? chart : 0)
        case .fanSpeed: return 42 + (preferences.showMenuBarFanChart ? chart : 0)
        case .battery:  return 42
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
            } else if visibleStats.isEmpty {
                Text("Mac Stats")
                    .font(compactFont)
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

    private var visibleStats: [MenuBarStatID] {
        preferences.menuBarStatOrder.filter { Self.isEnabled($0, preferences: preferences) }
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

    private enum StatusLevel: Int, Comparable {
        case normal, warning, critical
        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Worst status across the core metrics, so the single icon still turns
    /// yellow or red when anything needs attention.
    private var overallStatus: StatusLevel {
        let profile = systemMonitor.thermalProfile
        var levels: [StatusLevel] = []

        let cpu = systemMonitor.cpuUsage
        levels.append(cpu >= 70 ? .critical : cpu >= 30 ? .warning : .normal)

        if systemMonitor.memoryUsage.total > 0 {
            let mem = systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total * 100
            levels.append(mem >= 85 ? .critical : mem >= 60 ? .warning : .normal)
        }
        if systemMonitor.diskUsage.total > 0 {
            let disk = (systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total * 100
            levels.append(disk >= 90 ? .critical : disk >= 75 ? .warning : .normal)
        }

        let temp = systemMonitor.cpuTemperature
        levels.append(temp >= profile.tempOrange ? .critical : temp >= profile.tempYellow ? .warning : .normal)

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
        let color: Color = switch overallStatus {
        case .normal:   neutral
        case .warning:  warning
        case .critical: .red
        }
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(valueColor(color))
            .frame(width: Self.compactWidth)
    }

    // MARK: Labels and charts

    /// The small caption above a value, as text ("CPU") or an SF Symbol.
    @ViewBuilder
    private func statLabel(_ text: String, symbol: String) -> some View {
        switch preferences.menuBarLabelStyle {
        case .text:
            Text(text)
                .font(compactFont)
        case .symbols:
            // Fixed to the text label's line height so values sit at the same baseline in both styles.
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
                .frame(height: 12)
        }
    }

    // A faint track behind each menu-bar chart so it reads as a contained widget
    // and keeps some contrast over busy wallpapers.
    @ViewBuilder
    private func sparklineBackdrop() -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(neutral.opacity(0.12))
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
        VStack(alignment: .center, spacing: compactSpacing) {
            statLabel("UP", symbol: "clock")
            Text(formatCompactUptime(systemMonitor.systemInfo.uptime))
                .font(dataFont)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(width: Self.slotWidth(.uptime, preferences: preferences))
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
            .padding(.vertical, 2)
            .frame(width: 28, height: 16)
            .background(sparklineBackdrop())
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
            .frame(width: 16, height: 16)
        }
    }

    @ViewBuilder
    private func cpuStatView() -> some View {
        HStack(spacing: 3) {
            VStack(alignment: .center, spacing: compactSpacing) {
                statLabel("CPU", symbol: "cpu")
                Text(systemMonitor.cpuUsage < 10 ? String(format: "%.0f%%", systemMonitor.cpuUsage) : String(format: "%02.0f%%", systemMonitor.cpuUsage))
                    .font(dataFont)
                    .foregroundStyle(valueColor(cpuUsageColor()))
            }
            if preferences.showMenuBarCPUChart {
                menuBarChart(data: systemMonitor.cpuHistory, color: cpuUsageColor(),
                             minSpan: 15, fraction: systemMonitor.cpuUsage / 100)
            }
        }
        .frame(width: Self.slotWidth(.cpu, preferences: preferences))
        .monospacedDigit()
    }

    private func cpuUsageColor() -> Color {
        let usage = systemMonitor.cpuUsage
        switch usage {
        case 0..<30:
            return neutral
        case 30..<70:
            return warning
        case 70...100:
            return .red
        default:
            return neutral
        }
    }

    @ViewBuilder
    private func memoryStatView() -> some View {
        let memPct = systemMonitor.memoryUsage.total > 0
            ? (systemMonitor.memoryUsage.used / systemMonitor.memoryUsage.total) * 100 : 0.0
        HStack(spacing: 3) {
            VStack(alignment: .center, spacing: compactSpacing) {
                statLabel("MEM", symbol: "memorychip")
                Text(String(format: "%.0f%%", memPct))
                    .font(dataFont)
                    .foregroundStyle(valueColor(memUsageColor(memPct)))
            }
            if preferences.showMenuBarMemChart {
                menuBarChart(data: systemMonitor.memoryHistory, color: memUsageColor(memPct),
                             minSpan: 10, fraction: memPct / 100)
            }
        }
        .frame(width: Self.slotWidth(.memory, preferences: preferences))
        .monospacedDigit()
    }

    private func memUsageColor(_ pct: Double) -> Color {
        switch pct {
        case 0..<60: return neutral
        case 60..<85: return warning
        default:     return .red
        }
    }

    @ViewBuilder
    private func diskStatView() -> some View {
        let used = systemMonitor.diskUsage.total > 0
            ? ((systemMonitor.diskUsage.total - systemMonitor.diskUsage.free) / systemMonitor.diskUsage.total) * 100
            : 0.0
        VStack(alignment: .center, spacing: compactSpacing) {
            statLabel("DSK", symbol: "internaldrive")
            Text(String(format: "%.0f%%", used))
                .font(dataFont)
                .foregroundStyle(valueColor(diskUsageColor(used)))
        }
        .frame(width: Self.slotWidth(.disk, preferences: preferences))
        .monospacedDigit()
    }

    private func diskUsageColor(_ pct: Double) -> Color {
        switch pct {
        case 0..<75: return neutral
        case 75..<90: return warning
        default:     return .red
        }
    }

    @ViewBuilder
    private func networkStatCompactView() -> some View {
        let unitType: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
        let uploadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.upload, unitType: unitType, autoScale: preferences.autoScaleNetwork)
        let downloadFormatted = NetworkFormatter.formatNetworkValue(systemMonitor.networkUsage.download, unitType: unitType, autoScale: preferences.autoScaleNetwork)

        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                Image(systemName: "arrow.up")
                    .foregroundStyle(valueColor(.red))
                    .font(.system(size: 8, weight: .semibold))
                    .frame(width: 9, alignment: .center)
                Text("\(uploadFormatted.value)\(uploadFormatted.unit)")
                    .font(networkFont)
                    .lineLimit(1)
            }
            HStack(spacing: 2) {
                Image(systemName: "arrow.down")
                    .foregroundStyle(valueColor(.blue))
                    .font(.system(size: 8, weight: .semibold))
                    .frame(width: 9, alignment: .center)
                Text("\(downloadFormatted.value)\(downloadFormatted.unit)")
                    .font(networkFont)
                    .lineLimit(1)
            }
        }
        .fixedSize()
        .monospacedDigit()
    }

    @ViewBuilder
    private func powerStatView() -> some View {
        let watts = systemMonitor.dcInPower > 0 ? systemMonitor.dcInPower : systemMonitor.powerConsumptionInfo.totalSystemPower
        HStack(spacing: 3) {
            VStack(alignment: .center, spacing: compactSpacing) {
                statLabel("PWR", symbol: "bolt.fill")
                Text(String(format: "%.0fW", watts))
                    .font(dataFont)
                    .foregroundStyle(valueColor(powerColor(for: watts)))
            }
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
        HStack(spacing: 3) {
            VStack(alignment: .center, spacing: compactSpacing) {
                statLabel("TMP", symbol: "thermometer.medium")
                Text(String(format: "%.0f\(unit)", value))
                    .font(dataFont)
                    .foregroundStyle(valueColor(tempColor(for: temp)))
            }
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
        HStack(spacing: 3) {
            VStack(alignment: .center, spacing: compactSpacing) {
                statLabel("FAN", symbol: "fanblades.fill")
                Text(fan.isEstimate ? "---" : formatRPM(fan.rpm))
                    .font(dataFont)
            }
            if preferences.showMenuBarFanChart {
                menuBarChart(data: systemMonitor.fanHistory, color: isLightBar ? .teal : .cyan,
                             minSpan: 500, fraction: fan.rpm / maxRPM)
            }
        }
        .frame(width: Self.slotWidth(.fanSpeed, preferences: preferences))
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
        VStack(alignment: .center, spacing: compactSpacing) {
            if showsBattery {
                statLabel("BAT", symbol: batterySymbol(battery.chargeLevel))
                Text(String(format: "%.0f%%", battery.chargeLevel))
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
        .frame(width: Self.slotWidth(.battery, preferences: preferences))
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
