//
//  OtherMacsView.swift
//  Mac Stats
//
//  The dropdown's Remote Macs section: one card per Mac on the local network
//  that is running Mac Stats with sharing on (see PeerStats.swift).
//

import SwiftUI

struct OtherMacsSectionView: View {
    let browser: PeerStatsBrowser

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            ForEach(browser.peers) { peer in
                PeerCard(peer: peer)
            }
            Text("Macs running Mac Stats with sharing on (Settings › General) appear here.")
                .font(.system(size: Theme.FontSize.caption))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Spacing.xs)
        }
        .padding(Theme.Spacing.lg)
    }
}

private struct PeerCard: View {
    @EnvironmentObject var preferences: PreferencesManager
    let peer: PeerStatsBrowser.Peer

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header
            if let stats = peer.stats {
                readings(stats)
            }
        }
        .padding(Theme.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
        .opacity(peer.stats == nil || peer.isResponding ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(peer.displayName)
                    .font(.system(size: Theme.FontSize.headline, weight: .semibold))
                    .lineLimit(1)
                if let stats = peer.stats {
                    Text([stats.model, stats.osVersion].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Spacing.sm)
            Group {
                if peer.stats == nil {
                    Text(peer.failures > 2 ? "Not responding" : "Connecting…")
                } else if !peer.isResponding {
                    Text("Not responding")
                } else if let stats = peer.stats {
                    Text("Up \(Self.uptime(stats.uptime))")
                        .monospacedDigit()
                }
            }
            .font(.system(size: Theme.FontSize.caption))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func readings(_ stats: PeerStats) -> some View {
        // CPU with its recent trend, as on the CPU section.
        HStack(alignment: .bottom, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 0) {
                Text("CPU")
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(String(format: "%.0f%%", stats.cpu))
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(StatColorScale.cpu(stats.cpu))
            }
            .frame(width: 64, alignment: .leading)
            if stats.cpuHistory.count >= 2 {
                TileSparkline(data: stats.cpuHistory)
                    .fill(StatColorScale.cpu(stats.cpu).opacity(0.12))
                    .overlay(
                        TileSparkline(data: stats.cpuHistory, closed: false)
                            .stroke(StatColorScale.cpu(stats.cpu).opacity(0.8),
                                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    )
                    .frame(height: 30)
                    .accessibilityHidden(true)
            }
        }

        HStack(spacing: Theme.Spacing.md) {
            meter("Memory", percent: stats.memoryPercent, color: memoryColor(stats),
                  detail: String(format: "%.0f of %.0f GB", stats.memoryUsedGB, stats.memoryTotalGB))
            meter("Disk", percent: stats.diskPercent, color: StatColorScale.disk(stats.diskPercent),
                  detail: String(format: "%.0f GB free", stats.diskFreeGB))
        }

        let extras = extraReadings(stats)
        if !extras.isEmpty {
            Text(extras.joined(separator: "  ·  "))
                .font(.system(size: Theme.FontSize.caption))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func meter(_ label: String, percent: Double, color: Color, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(String(format: "%.0f%%", percent))
                    .font(.system(size: Theme.FontSize.body, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(color)
                            .frame(width: proxy.size.width * min(max(percent / 100, 0), 1))
                    }
                }
            Text(detail)
                .font(.system(size: Theme.FontSize.caption))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    /// Memory follows the other Mac's own pressure reading when it is raised.
    private func memoryColor(_ stats: PeerStats) -> Color {
        switch stats.memoryPressure {
        case "critical": return .red
        case "warning":  return .orange
        default:         return StatColorScale.memory(stats.memoryPercent)
        }
    }

    private func extraReadings(_ stats: PeerStats) -> [String] {
        var parts: [String] = []
        if stats.cpuTemperature > 0 {
            parts.append(preferences.temperatureUnit == .fahrenheit
                         ? String(format: "%.0f°F", TemperatureMonitor.celsiusToFahrenheit(stats.cpuTemperature))
                         : String(format: "%.0f°C", stats.cpuTemperature))
        }
        if stats.watts > 0 { parts.append(String(format: "%.0f W", stats.watts)) }
        if stats.fanRPM > 0 { parts.append(String(format: "%.0f rpm", stats.fanRPM)) }
        let unit: NetworkFormatter.UnitType = preferences.networkUnit == .bits ? .bits : .bytes
        let down = NetworkFormatter.formatNetworkValue(stats.download, unitType: unit, autoScale: preferences.autoScaleNetwork)
        let up = NetworkFormatter.formatNetworkValue(stats.upload, unitType: unit, autoScale: preferences.autoScaleNetwork)
        parts.append("↓ \(down.value) \(down.unit)  ↑ \(up.value) \(up.unit)")
        return parts
    }

    private static func uptime(_ seconds: TimeInterval) -> String {
        let t = Int(seconds)
        let d = t / 86400, h = (t % 86400) / 3600, m = (t % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }
}
