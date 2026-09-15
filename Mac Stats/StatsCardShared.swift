//
//  StatsCardShared.swift
//  Mac Stats
//
//  Row views, colors, icons, and formatters shared by CardBasedStatsView
//  and TabbedStatsView. These were previously duplicated in both files —
//  add to this file rather than either view so the two dropdown styles
//  stay consistent.
//

import SwiftUI
import AppKit

// MARK: - Process Row

/// One row in a "Top Processes" list. `glassStyle` selects the card-based
/// view's liquid-glass chip; the default is the tabbed view's flat background.
struct StatsProcessRow: View {
    let process: SystemProcessInfo
    let isCPUView: Bool
    var glassStyle: Bool = false

    var body: some View {
        let row = HStack {
            HStack(spacing: 6) {
                Image(systemName: getProcessIcon(for: process.name))
                    .foregroundStyle(getProcessIconColor(for: process.name))
                    .font(.caption)
                    .frame(width: 12)

                Text(process.name)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer()

            Text(processValueText(process: process, isCPUView: isCPUView))
                .font(.caption)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(usageColor(for: isCPUView ? process.cpuUsage : process.memoryUsage,
                                            thresholds: isCPUView ? (30, 70) : (5, 15)))
                .frame(width: 45, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)

        if glassStyle {
            row.liquidGlass(material: .ultraThin, cornerRadius: 6, shadowRadius: 2, shadowOpacity: 0.1)
        } else {
            row
                .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

// MARK: - Shared colors, icons, and formatters
//
// Free functions (not type members) so the existing unqualified call sites in
// both views resolve unchanged.

func getSignalStrengthColor(for signalStrength: Int) -> Color {
    let percentage = max(0, min(100, (signalStrength + 90) * 100 / 60))
    switch percentage {
    case 75...100:
        return .green
    case 50..<75:
        return .yellow
    case 25..<50:
        return .orange
    default:
        return .red
    }
}

func getSecurityColor(for securityType: String) -> Color {
    switch securityType.lowercased() {
    case "open":
        return .red
    case let type where type.contains("wpa3") || type.contains("enterprise"):
        return .green
    case let type where type.contains("wpa2"):
        return .blue
    case let type where type.contains("wpa"):
        return .yellow
    case "wep":
        return .orange
    default:
        return .secondary
    }
}

func getProcessIcon(for processName: String) -> String {
    let lowercaseName = processName.lowercased()

    if lowercaseName.contains("kernel") || lowercaseName.contains("system") {
        return "gear"
    } else if lowercaseName.contains("safari") || lowercaseName.contains("chrome") || lowercaseName.contains("firefox") {
        return "globe"
    } else if lowercaseName.contains("xcode") || lowercaseName.contains("code") || lowercaseName.contains("developer") {
        return "hammer"
    } else {
        return "app"
    }
}

func getProcessIconColor(for processName: String) -> Color {
    let lowercaseName = processName.lowercased()

    if lowercaseName.contains("kernel") || lowercaseName.contains("system") {
        return .gray
    } else if lowercaseName.contains("safari") || lowercaseName.contains("chrome") || lowercaseName.contains("firefox") {
        return .blue
    } else if lowercaseName.contains("xcode") || lowercaseName.contains("code") {
        return .purple
    } else {
        return .secondary
    }
}

func processValueText(process: SystemProcessInfo, isCPUView: Bool) -> String {
    let value = isCPUView ? process.cpuUsage : process.memoryUsage
    return "\(String(format: "%.1f", value))%"
}

func usageColor(for usage: Double, thresholds: (low: Double, high: Double)) -> Color {
    switch usage {
    case 0..<thresholds.low:
        return .green
    case thresholds.low..<thresholds.high:
        return .yellow
    case thresholds.high...100:
        return .red
    default:
        return .gray
    }
}

func memoryUsageColor(for percentage: Double) -> Color {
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

func memoryPressureColor(for percentage: Double) -> Color {
    switch percentage {
    case 0..<60:
        return .green
    case 60..<80:
        return .yellow
    case 80...100:
        return .red
    default:
        return .gray
    }
}

func memoryPressureText(for percentage: Double) -> String {
    switch percentage {
    case 0..<60:
        return "Normal"
    case 60..<80:
        return "Warning"
    case 80...100:
        return "Critical"
    default:
        return "Unknown"
    }
}

/// Battery and UPS share the same charge-level color scale.
func batteryChargeColor(for charge: Double) -> Color {
    switch charge {
    case 0..<20:
        return .red
    case 20..<50:
        return .yellow
    case 50...100:
        return .green
    default:
        return .gray
    }
}

func upsChargeColor(for charge: Double) -> Color {
    batteryChargeColor(for: charge)
}

/// Battery and UPS share the same SF Symbol ladder.
func batteryIconName(charge: Double, isCharging: Bool) -> String {
    if isCharging {
        return "battery.100.bolt"
    }
    switch charge {
    case 90...100:
        return "battery.100"
    case 75..<90:
        return "battery.75"
    case 50..<75:
        return "battery.50"
    case 25..<50:
        return "battery.25"
    case 10..<25:
        return "battery.10"
    default:
        return "battery.0"
    }
}

func batteryIconColor(charge: Double, isCharging: Bool) -> Color {
    if isCharging {
        return .green
    }
    switch charge {
    case 80...100:
        return .green
    case 20..<80:
        return .yellow
    default:
        return .red
    }
}

func getPowerSourceColor(for powerSource: String) -> Color {
    switch powerSource {
    case "AC Power":
        return .green
    case "UPS Power":
        return .orange
    case "Battery Power":
        return .red
    default:
        return .secondary
    }
}

func fanSpeedColor(for rpm: Double) -> Color {
    let percentage = (rpm / 6000.0) * 100
    switch percentage {
    case 0..<30:
        return .green
    case 30..<60:
        return .yellow
    case 60..<80:
        return .orange
    case 80...100:
        return .red
    default:
        return .gray
    }
}

func getThermalPressureIcon(for state: Int) -> String {
    switch state {
    case 0:
        return "checkmark.circle.fill"
    case 1:
        return "exclamationmark.triangle.fill"
    case 2:
        return "thermometer.sun.fill"
    case 3:
        return "flame.fill"
    default:
        return "exclamationmark.octagon.fill"
    }
}

func getThermalPressureColor(for state: Int) -> Color {
    switch state {
    case 0:
        return .green
    case 1:
        return .yellow
    case 2:
        return .orange
    case 3:
        return .red
    default:
        return .purple
    }
}

func formatTime(_ minutes: Double) -> String {
    if minutes <= 0 || minutes == -1 || minutes.isNaN || minutes.isInfinite {
        return "Calculating..."
    }

    let totalMinutes = Int(minutes)
    let hours = totalMinutes / 60
    let mins = totalMinutes % 60

    if hours > 0 {
        return "\(hours)h \(mins)m"
    } else if mins > 0 {
        return "\(mins)m"
    } else {
        return "Calculating..."
    }
}

func formatUptime(_ uptime: TimeInterval) -> String {
    let totalSeconds = Int(uptime)
    let days = totalSeconds / (24 * 3600)
    let hours = (totalSeconds % (24 * 3600)) / 3600
    let minutes = (totalSeconds % 3600) / 60

    if days > 0 {
        return "\(days)d \(hours)h \(minutes)m"
    } else if hours > 0 {
        return "\(hours)h \(minutes)m"
    } else {
        return "\(minutes)m"
    }
}

func formatBootTime(_ bootTime: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: bootTime)
}
