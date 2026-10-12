//
//  ExpandableHistoryChart.swift
//  Mac Stats
//
//  A dropdown chart that expands in place when clicked, swapping the live
//  few-minute sparkline for the last hour from the stats history log.
//

import SwiftUI

struct ExpandableHistoryChart<Live: View>: View {
    let metric: HistoryMetric
    let color: Color
    let live: Live

    @Environment(StatsHistoryLogger.self) private var statsHistory
    @EnvironmentObject private var preferences: PreferencesManager
    @State private var isExpanded = false
    @State private var hourValues: [Double] = []

    private static var liveHeight: CGFloat { 50 }
    private static var expandedHeight: CGFloat { 110 }

    init(metric: HistoryMetric, color: Color, @ViewBuilder live: () -> Live) {
        self.metric = metric
        self.color = color
        self.live = live()
    }

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) {
                isExpanded.toggle()
            }
        } label: {
            Group {
                if isExpanded {
                    hourChart
                        .frame(height: Self.expandedHeight)
                } else {
                    live
                        .frame(height: Self.liveHeight)
                }
            }
            .overlay(alignment: .topTrailing) {
                Text(isExpanded ? "1H" : "Live")
                    .font(.system(size: Theme.FontSize.caption, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.top, 3)
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(isExpanded ? "Click to show live usage" : "Click to show the last hour")
        .accessibilityLabel("\(metric.title) chart")
        .accessibilityValue(isExpanded ? "Last hour" : "Live")
        // Reloads on expand, and again each time the logger appends a minute's sample.
        .task(id: isExpanded ? statsHistory.rowCount : -1) {
            guard isExpanded else { return }
            await loadLastHour()
        }
    }

    @ViewBuilder
    private var hourChart: some View {
        if hourValues.count >= 2 {
            MetricChart(data: hourValues, color: color,
                        fixedDomain: metric.isPercent ? 0...100 : nil) { top in
                metric.format(top, unit: preferences.temperatureUnit)
            }
        } else {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(.quaternary)
                .overlay(
                    Text("Collecting history (one sample a minute)…")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                )
        }
    }

    private func loadLastHour() async {
        let url = statsHistory.fileURL
        // Parsing up to two weeks of CSV, so keep it off the main thread.
        let samples = await Task.detached(priority: .userInitiated) {
            let cutoff = Date().addingTimeInterval(-3_600)
            return HistoryStore.load(from: url).filter { $0.date >= cutoff }
        }.value
        hourValues = samples.compactMap { metric.value(in: $0, unit: preferences.temperatureUnit) }
    }
}
