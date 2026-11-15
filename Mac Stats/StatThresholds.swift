//
//  StatThresholds.swift
//  Mac Stats
//
//  The percentages at which CPU, memory, and disk readings change colour, and
//  the colour scales built on them. One set of thresholds drives the menu bar
//  item, the dropdown, the Overview tiles, and the tab alert dots, so a reading
//  is never one colour in the menu bar and another in the dropdown.
//

import SwiftUI

struct StatThresholds: Codable, Equatable {
    /// Where a metric turns to its warning colour and its critical colour, in percent.
    struct Level: Codable, Equatable {
        var warning: Double
        var critical: Double
    }

    var cpu = Level(warning: 60, critical: 80)
    var memory = Level(warning: 70, critical: 85)
    var disk = Level(warning: 75, critical: 90)

    static let `default` = StatThresholds()

    /// Smallest gap kept between a warning level and its critical level.
    static let minimumGap: Double = 5
    static let warningRange: ClosedRange<Double> = 10...90
    static let criticalRange: ClosedRange<Double> = 15...95
}

enum StatStatus: Int, Comparable {
    case normal, warning, critical
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum StatColorScale {
    /// The thresholds in force. PreferencesManager keeps this in step with the
    /// user's settings; it lives here so views without the preferences object
    /// (and the menu bar renderer) read the same values.
    static var thresholds = StatThresholds.default

    static func status(_ percent: Double, _ level: StatThresholds.Level) -> StatStatus {
        if percent >= level.critical { return .critical }
        if percent >= level.warning { return .warning }
        return .normal
    }

    /// Dropdown colours: green when idle, blue for ordinary load, then orange and red.
    static func cpu(_ usage: Double) -> Color {
        fourTier(usage, thresholds.cpu, calmBelow: 30)
    }

    static func memory(_ percent: Double) -> Color {
        fourTier(percent, thresholds.memory, calmBelow: 50)
    }

    static func disk(_ percent: Double) -> Color {
        switch status(percent, thresholds.disk) {
        case .normal:   return .mint
        case .warning:  return .orange
        case .critical: return .red
        }
    }

    private static func fourTier(_ percent: Double, _ level: StatThresholds.Level, calmBelow: Double) -> Color {
        switch status(percent, level) {
        case .critical: return .red
        case .warning:  return .orange
        case .normal:   return percent < min(calmBelow, level.warning) ? .green : .blue
        }
    }
}
