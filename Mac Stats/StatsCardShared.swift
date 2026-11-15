//
//  StatsCardShared.swift
//  Mac Stats
//
//  Colour scales and formatters shared by the dropdown's sections.
//

import SwiftUI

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
