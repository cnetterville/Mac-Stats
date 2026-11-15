//
//  HistoryView.swift
//  Mac Stats
//
//  A chart viewer for the CSV written by StatsHistoryLogger: pick a metric and a
//  time range and see the trend, with min/avg/max and hover-to-inspect.
//

import SwiftUI
import Charts

// MARK: - Data

nonisolated struct HistorySample: Sendable {
    let date: Date
    let cpu: Double
    let memory: Double
    let disk: Double
    let temperature: Double
    let fan: Double
    let power: Double
    let battery: Double?
}

nonisolated enum HistoryStore {
    /// Parses the logger's CSV. Malformed rows are skipped rather than failing the whole load.
    static func load(from url: URL) -> [HistorySample] {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let formatter = ISO8601DateFormatter()
        var samples: [HistorySample] = []

        for line in content.split(separator: "\n").dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 8, let date = formatter.date(from: String(fields[0])) else { continue }
            samples.append(HistorySample(
                date: date,
                cpu: Double(fields[1]) ?? 0,
                memory: Double(fields[2]) ?? 0,
                disk: Double(fields[3]) ?? 0,
                temperature: Double(fields[4]) ?? 0,
                fan: Double(fields[5]) ?? 0,
                power: Double(fields[6]) ?? 0,
                battery: Double(fields[7])
            ))
        }
        return samples.sorted { $0.date < $1.date }
    }
}

enum HistoryMetric: String, CaseIterable, Identifiable {
    case cpu, memory, disk, temperature, fan, power, battery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .disk: return "Disk"
        case .temperature: return "Temp"
        case .fan: return "Fan"
        case .power: return "Power"
        case .battery: return "Battery"
        }
    }

    var color: Color {
        switch self {
        case .cpu: return .blue
        case .memory: return .purple
        case .disk: return .teal
        case .temperature: return .orange
        case .fan: return .mint
        case .power: return .yellow
        case .battery: return .green
        }
    }

    var isPercent: Bool {
        switch self {
        case .cpu, .memory, .disk, .battery: return true
        case .temperature, .fan, .power: return false
        }
    }

    func value(in sample: HistorySample, unit: TemperatureUnit) -> Double? {
        switch self {
        case .cpu: return sample.cpu
        case .memory: return sample.memory
        case .disk: return sample.disk
        case .temperature:
            guard sample.temperature > 0 else { return nil }
            return unit == .fahrenheit ? sample.temperature * 9 / 5 + 32 : sample.temperature
        case .fan: return sample.fan
        case .power: return sample.power
        case .battery: return sample.battery
        }
    }

    func format(_ value: Double, unit: TemperatureUnit) -> String {
        switch self {
        case .cpu, .memory, .disk: return String(format: "%.1f%%", value)
        case .battery: return String(format: "%.0f%%", value)
        case .temperature: return String(format: "%.1f%@", value, unit.symbol)
        case .fan: return String(format: "%.0f RPM", value)
        case .power: return String(format: "%.1f W", value)
        }
    }
}

enum HistoryRange: String, CaseIterable, Identifiable {
    case hour = "1H"
    case sixHours = "6H"
    case day = "24H"
    case week = "7D"
    case all = "All"

    var id: String { rawValue }

    var duration: TimeInterval? {
        switch self {
        case .hour: return 3_600
        case .sixHours: return 6 * 3_600
        case .day: return 24 * 3_600
        case .week: return 7 * 24 * 3_600
        case .all: return nil
        }
    }
}

private struct HistoryPoint: Identifiable {
    let id: Int
    let date: Date
    let value: Double
    /// Increments across gaps (app not running) so the chart doesn't draw a line through them.
    let segment: Int
}

private struct HistorySummary {
    let min: Double
    let avg: Double
    let max: Double
    let latest: Double
}

// MARK: - View

struct HistoryView: View {
    let statsHistory: StatsHistoryLogger
    @EnvironmentObject private var preferences: PreferencesManager

    @State private var samples: [HistorySample] = []
    @State private var isLoading = true
    @State private var metric: HistoryMetric = .cpu
    @State private var range: HistoryRange = .day
    @State private var points: [HistoryPoint] = []
    @State private var summary: HistorySummary?
    @State private var selectedDate: Date?

    private static let maxChartPoints = 300
    private static let minimumGap: TimeInterval = 5 * 60

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            controls
            summaryRow
            chartArea
        }
        .padding(20)
        .frame(minWidth: 580, minHeight: 440)
        .task(id: statsHistory.rowCount) {
            await reload()
        }
        .onChange(of: metric) { recompute() }
        .onChange(of: range) { recompute() }
        .onChange(of: preferences.temperatureUnit) { recompute() }
    }

    // MARK: Sections

    private var controls: some View {
        HStack {
            Picker("Metric", selection: $metric) {
                ForEach(HistoryMetric.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker("Range", selection: $range) {
                ForEach(HistoryRange.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 220)
        }
    }

    @ViewBuilder
    private var summaryRow: some View {
        if let summary {
            let unit = preferences.temperatureUnit
            HStack(spacing: 0) {
                summaryItem("Now", metric.format(summary.latest, unit: unit))
                summaryItem("Min", metric.format(summary.min, unit: unit))
                summaryItem("Average", metric.format(summary.avg, unit: unit))
                summaryItem("Max", metric.format(summary.max, unit: unit))
            }
        }
    }

    private func summaryItem(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var chartArea: some View {
        if isLoading && samples.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if points.isEmpty {
            ContentUnavailableView(
                "No Data",
                systemImage: "chart.xyaxis.line",
                description: Text("Mac Stats logs one sample per minute. Data for this metric and range will appear here once it has been collected.")
            )
        } else {
            chart
        }
    }

    private var chart: some View {
        let unit = preferences.temperatureUnit
        let selected = selectedPoint

        return Chart {
            ForEach(points) { point in
                AreaMark(
                    x: .value("Time", point.date),
                    y: .value(metric.title, point.value),
                    series: .value("Segment", point.segment)
                )
                .foregroundStyle(metric.color.opacity(0.15))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Time", point.date),
                    y: .value(metric.title, point.value),
                    series: .value("Segment", point.segment)
                )
                .foregroundStyle(metric.color)
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }

            if let selected {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 2) {
                            Text(metric.format(selected.value, unit: unit))
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                            Text(selected.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                PointMark(
                    x: .value("Selected", selected.date),
                    y: .value(metric.title, selected.value)
                )
                .foregroundStyle(metric.color)
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisValueLabel(format: xAxisFormat)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(.quaternary)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(yAxisLabel(number))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartPlotStyle { plot in
            plot
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
    }

    // MARK: Derived values

    private func yAxisLabel(_ value: Double) -> String {
        switch metric {
        case .cpu, .memory, .disk, .battery: return String(format: "%.0f%%", value)
        case .temperature: return String(format: "%.0f%@", value, preferences.temperatureUnit.symbol)
        case .fan: return String(format: "%.0f", value)
        case .power: return String(format: "%.0f W", value)
        }
    }

    private var xAxisFormat: Date.FormatStyle {
        if let duration = range.duration, duration <= 24 * 3_600 {
            return .dateTime.hour().minute()
        }
        return .dateTime.month(.abbreviated).day().hour()
    }

    private var yDomain: ClosedRange<Double> {
        if metric.isPercent { return 0...100 }
        let values = points.map(\.value)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        if metric == .temperature {
            return max(0, (low - 5).rounded(.down))...max(high + 5, low + 10)
        }
        return 0...max(high * 1.15, 1)
    }

    private var selectedPoint: HistoryPoint? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    // MARK: Loading

    private func reload() async {
        let url = statsHistory.fileURL
        let loaded = await Task.detached(priority: .userInitiated) {
            HistoryStore.load(from: url)
        }.value
        samples = loaded
        isLoading = false
        recompute()
    }

    /// Filters to the chosen range, then averages into at most `maxChartPoints` buckets so a
    /// two-week history doesn't put 20,000 marks in the chart.
    private func recompute() {
        let unit = preferences.temperatureUnit
        let cutoff = range.duration.map { Date().addingTimeInterval(-$0) }

        let raw: [(date: Date, value: Double)] = samples.compactMap { sample in
            if let cutoff, sample.date < cutoff { return nil }
            guard let value = metric.value(in: sample, unit: unit) else { return nil }
            return (sample.date, value)
        }

        guard let first = raw.first, let last = raw.last else {
            points = []
            summary = nil
            return
        }

        let values = raw.map(\.value)
        summary = HistorySummary(
            min: values.min() ?? 0,
            avg: values.reduce(0, +) / Double(values.count),
            max: values.max() ?? 0,
            latest: last.value
        )

        let span = max(last.date.timeIntervalSince(first.date), 1)
        let bucketSize = max(span / Double(Self.maxChartPoints), 60)
        let gapThreshold = max(Self.minimumGap, bucketSize * 3)

        var result: [HistoryPoint] = []
        var segment = 0
        var bucketStart = first.date
        var bucketTimes: [TimeInterval] = []
        var bucketValues: [Double] = []
        var previousDate: Date?

        func flush() {
            guard !bucketValues.isEmpty else { return }
            let midDate = Date(timeIntervalSinceReferenceDate: bucketTimes.reduce(0, +) / Double(bucketTimes.count))
            if let previousDate, midDate.timeIntervalSince(previousDate) > gapThreshold {
                segment += 1
            }
            result.append(HistoryPoint(
                id: result.count,
                date: midDate,
                value: bucketValues.reduce(0, +) / Double(bucketValues.count),
                segment: segment
            ))
            previousDate = midDate
            bucketTimes.removeAll(keepingCapacity: true)
            bucketValues.removeAll(keepingCapacity: true)
        }

        for item in raw {
            if item.date.timeIntervalSince(bucketStart) >= bucketSize {
                flush()
                bucketStart = item.date
            }
            bucketTimes.append(item.date.timeIntervalSinceReferenceDate)
            bucketValues.append(item.value)
        }
        flush()

        points = result
    }
}
