//
//  OverviewTile.swift
//  Mac Stats
//
//  One metric tile on the dropdown's Overview tab: icon and name on top, the
//  value with a small trend of the recent readings, then a subtitle. Tiles
//  that have a detail tab are buttons that jump to it.
//

import SwiftUI

/// What a tile draws to show where its value has been.
enum OverviewTileTrend {
    case none
    /// Recent samples, oldest first. A nil domain scales to the data.
    case history([Double], domain: ClosedRange<Double>? = nil)
    /// A level from 0 to 1 (disk used, battery charge), drawn as a bar along the bottom edge.
    case level(Double)
}

struct OverviewTile: View {
    /// One row of the value area. Most tiles have a single line; Network has two.
    struct Line {
        var symbol: String? = nil
        let value: String
        var unit: String? = nil
    }

    let icon: String
    let label: String
    let lines: [Line]
    let subtitle: String
    let color: Color
    var trend: OverviewTileTrend = .none
    /// Spoken in place of the visible value, when the visible form is too terse.
    var spokenValue: String? = nil
    /// Name of the tab this tile opens, for the tooltip and VoiceOver hint.
    var destination: String? = nil
    var action: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
                .help(destination.map { "Open \($0)" } ?? label)
                .accessibilityLabel(label)
                .accessibilityValue(accessibilityValueText)
                .accessibilityHint(destination.map { "Opens the \($0) tab" } ?? "")
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue(accessibilityValueText)
        }
    }

    private var accessibilityValueText: String {
        let value = spokenValue ?? lines.map { "\($0.value)\($0.unit.map { " \($0)" } ?? "")" }.joined(separator: ", ")
        return "\(value), \(subtitle)"
    }

    private var isInteractive: Bool { action != nil }

    /// Neutral tiles (network, uptime) use `.primary` for the value; their trend is drawn in grey.
    private var trendColor: Color { color == .primary ? .secondary : color }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(label)
                    .lineLimit(1)
            }
            .font(.system(size: Theme.FontSize.caption, weight: .medium))
            .foregroundStyle(.secondary)

            // The trend sits beside text, never under it: next to the value on a
            // single-value tile, next to the subtitle when the value needs two full rows.
            HStack(alignment: .center, spacing: 6) {
                valueArea
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if lines.count == 1 { sparkline }
            }
            .frame(height: 26)

            HStack(alignment: .center, spacing: 6) {
                Text(subtitle)
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if lines.count > 1 { sparkline.frame(height: 12) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(alignment: .bottom) { levelBar }
        .overlay(alignment: .topTrailing) {
            // Shown on hover so it reads as a link without crowding the tile name.
            if isInteractive {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 12)
                    .padding(.trailing, 8)
                    .opacity(isHovering ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(baseFill)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }

    private var baseFill: Color {
        let base = colorScheme == .dark ? 0.06 : 0.045
        let tint: Color = colorScheme == .dark ? .white : .black
        return tint.opacity(isHovering && isInteractive ? base + 0.05 : base)
    }

    @ViewBuilder
    private var valueArea: some View {
        if lines.count == 1, let line = lines.first {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(line.value)
                    .font(.system(size: 17, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                if let unit = line.unit {
                    Text(unit)
                        .font(.system(size: Theme.FontSize.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        if let symbol = line.symbol {
                            Image(systemName: symbol)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 9)
                        }
                        Text(line.value)
                            .font(.system(size: Theme.FontSize.label, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(color)
                        if let unit = line.unit {
                            Text(unit)
                                .font(.system(size: Theme.FontSize.caption, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }
        }
    }

    @ViewBuilder
    private var sparkline: some View {
        if case .history(let data, let domain) = trend, data.count >= 2 {
            TileSparkline(data: data, domain: domain)
                .fill(trendColor.opacity(0.08))
                .overlay(
                    TileSparkline(data: data, domain: domain, closed: false)
                        .stroke(trendColor.opacity(0.75),
                                style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                )
                .frame(minWidth: 0, maxWidth: 40)
                .frame(maxHeight: 18)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var levelBar: some View {
        if case .level(let fraction) = trend {
            GeometryReader { proxy in
                Rectangle()
                    .fill(trendColor.opacity(0.6))
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
            .frame(height: 3)
            .background(trendColor.opacity(0.14))
            .accessibilityHidden(true)
        }
    }
}

/// The recent-history outline beside a tile's value. A plain Shape rather than
/// Swift Charts: there can be nine of these on screen redrawing every refresh.
struct TileSparkline: Shape {
    let data: [Double]
    var domain: ClosedRange<Double>? = nil
    /// Closed down to the baseline for the area fill; open for the line on top.
    var closed = true

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard data.count >= 2 else { return path }

        var lower = domain?.lowerBound ?? data.min() ?? 0
        var upper = domain?.upperBound ?? data.max() ?? 1
        if domain == nil {
            // Keep a flat or nearly flat series from being stretched to full height.
            let span = max(upper - lower, max(abs(upper) * 0.2, 1))
            let mid = (upper + lower) / 2
            lower = max(0, mid - span / 2)
            upper = lower + span
        }
        let range = max(upper - lower, 0.0001)
        let step = rect.width / CGFloat(data.count - 1)
        // Leave a point of headroom so the line isn't clipped at the top.
        let height = rect.height - 1

        for (index, value) in data.enumerated() {
            let fraction = min(max((value - lower) / range, 0), 1)
            let point = CGPoint(x: rect.minX + CGFloat(index) * step,
                                y: rect.maxY - height * CGFloat(fraction))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
