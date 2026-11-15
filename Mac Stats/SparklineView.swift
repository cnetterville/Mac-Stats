//
//  SparklineView.swift
//  Mac Stats
//
//  Created by Curtis Netterville on 8/29/25.
//

import SwiftUI
import Charts

// Single-series sparkline using Swift Charts.
struct SparklineView: View {
    let data: [Double]
    let lineColor: Color
    let lineWidth: CGFloat
    var fixedMin: Double? = nil
    var fixedMax: Double? = nil
    var showsArea = true
    var endPointSize: CGFloat = 20

    init(data: [Double], lineColor: Color = .blue, lineWidth: CGFloat = 2.0,
         fixedMin: Double? = nil, fixedMax: Double? = nil,
         showsArea: Bool = true, endPointSize: CGFloat = 20) {
        self.data = data
        self.lineColor = lineColor
        self.lineWidth = lineWidth
        self.fixedMin = fixedMin
        self.fixedMax = fixedMax
        self.showsArea = showsArea
        self.endPointSize = endPointSize
    }

    private var yDomain: ClosedRange<Double> {
        let lo = fixedMin ?? data.min() ?? 0
        let hi = fixedMax ?? data.max() ?? 1
        return lo == hi ? lo...(lo + 1) : lo...hi
    }

    var body: some View {
        if data.count < 2 {
            Rectangle().fill(Color.clear)
        } else {
            Chart {
                ForEach(Array(data.enumerated()), id: \.offset) { index, value in
                    if showsArea {
                        AreaMark(
                            x: .value("i", index),
                            y: .value("v", value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [lineColor.opacity(0.45), lineColor.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }

                    LineMark(
                        x: .value("i", index),
                        y: .value("v", value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(lineColor)
                    .lineStyle(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                }

                if let last = data.last {
                    PointMark(
                        x: .value("i", data.count - 1),
                        y: .value("v", last)
                    )
                    .foregroundStyle(lineColor)
                    .symbolSize(endPointSize)
                }
            }
            .chartLegend(.hidden)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXScale(domain: 0...(data.count - 1))
            .chartYScale(domain: yDomain)
            .chartPlotStyle { $0.background(Color.clear) }
        }
    }
}

// Shared dropdown chart: one flat-colour line over a faint area on the system
// quaternary fill, with the top of the scale labelled so the axis is never a guess.
struct MetricChart: View {
    let data: [Double]
    let color: Color
    var fixedDomain: ClosedRange<Double>? = nil
    var minTop: Double = 1
    let scaleLabel: (Double) -> String

    private var bottom: Double { fixedDomain?.lowerBound ?? 0 }
    private var top: Double {
        if let fixedDomain { return fixedDomain.upperBound }
        return max(data.max() ?? 0, minTop)
    }

    var body: some View {
        Group {
            if data.count < 2 {
                Color.clear
            } else {
                Chart {
                    ForEach(Array(data.enumerated()), id: \.offset) { index, value in
                        AreaMark(
                            x: .value("i", index),
                            yStart: .value("base", bottom),
                            yEnd: .value("v", value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(color.opacity(0.15))

                        LineMark(
                            x: .value("i", index),
                            y: .value("v", value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    }

                    if let last = data.last {
                        PointMark(x: .value("i", data.count - 1), y: .value("v", last))
                            .foregroundStyle(color)
                            .symbolSize(24)
                    }
                }
                .chartLegend(.hidden)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartXScale(domain: 0...(data.count - 1))
                .chartYScale(domain: bottom...max(top, bottom + 0.001))
                .chartPlotStyle { $0.background(Color.clear) }
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(.quaternary)
        )
        .overlay(alignment: .topLeading) {
            Text(scaleLabel(top))
                .font(.system(size: Theme.FontSize.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 6)
                .padding(.top, 3)
        }
        // Read as one element with the latest reading, rather than a run of
        // unlabeled marks. Callers add the metric's name as the label.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("History chart")
        .accessibilityValue(data.last.map { "Latest \(scaleLabel($0)), scale tops out at \(scaleLabel(top))" } ?? "No data yet")
    }
}

// Bar histogram for the menu bar — one vertical bar per sample, newest on the
// right. Drawn with Canvas rather than Swift Charts to stay crisp at ~16 pt tall.
//
// Bars are sized so the whole history fits the width, and snapped to device
// pixels so nothing lands on a half pixel. With a full history each bar is
// 1 pt wide and the bars touch: a 1 px gap would leave half the plot empty and
// make the chart read dim at menu bar size. Gaps return when bars are wider.
struct BarHistogramView: View {
    let data: [Double]
    let barColor: Color
    var fixedMin: Double? = nil
    var fixedMax: Double? = nil
    /// Widest a single bar's slot may get when there are only a few samples.
    var maxSlotWidth: CGFloat = 2

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Canvas { context, size in
            guard !data.isEmpty, size.width > 0 else { return }

            let pixel = 1 / max(displayScale, 1)
            // Whole pixels per sample, so every bar is the same width.
            let ideal = min(size.width / CGFloat(data.count), maxSlotWidth)
            let slot = max(pixel, (ideal / pixel).rounded(.down) * pixel)
            let gap = slot >= 3 * pixel ? pixel : 0
            let barWidth = slot - gap

            // If the history is longer than the width allows, keep the newest samples.
            let maxBars = max(1, Int((size.width + gap) / slot))
            let samples = data.suffix(maxBars)

            let lo = fixedMin ?? samples.min() ?? 0
            let hi = fixedMax ?? samples.max() ?? 1
            let range = max(hi - lo, 0.001)

            // Right-align so the newest sample hugs the right edge
            var x = size.width - CGFloat(samples.count) * slot + gap
            let count = samples.count
            for (index, value) in samples.enumerated() {
                let fraction = min(max((value - lo) / range, 0), 1)
                // Heights snap to pixels too; an idle sample still shows one pixel row.
                let barHeight = max(pixel, (size.height * CGFloat(fraction) / pixel).rounded() * pixel)
                let rect = CGRect(x: x, y: size.height - barHeight,
                                  width: barWidth, height: barHeight)
                // Older samples fade so the direction of time reads at a glance.
                let age = count > 1 ? Double(index) / Double(count - 1) : 1
                context.fill(Path(rect), with: .color(barColor.opacity(0.4 + 0.6 * age)))
                x += slot
            }
        }
    }
}

// Multi-series sparkline using Swift Charts.
struct MultiSeriesSparklineView: View {
    let series: [(data: [Double], color: Color)]
    let lineWidth: CGFloat

    init(series: [(data: [Double], color: Color)], lineWidth: CGFloat = 2.0) {
        self.series = series
        self.lineWidth = lineWidth
    }

    private var allValues: [Double] { series.flatMap { $0.data } }

    private var yDomain: ClosedRange<Double> {
        let lo = allValues.min() ?? 0
        let hi = allValues.max() ?? 1
        return lo == hi ? lo...(lo + 1) : lo...hi
    }

    private var maxSamples: Int {
        series.map { $0.data.count }.max() ?? 0
    }

    var body: some View {
        if allValues.count < 2 {
            Rectangle().fill(Color.clear)
        } else {
            Chart {
                ForEach(Array(series.enumerated()), id: \.offset) { seriesIndex, seriesData in
                    ForEach(Array(seriesData.data.enumerated()), id: \.offset) { i, value in
                        LineMark(
                            x: .value("i", i),
                            y: .value("v", value),
                            series: .value("s", seriesIndex)
                        )
                        .foregroundStyle(seriesData.color)
                        .lineStyle(StrokeStyle(lineWidth: lineWidth))
                    }
                }
            }
            .chartLegend(.hidden)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXScale(domain: 0...max(1, maxSamples - 1))
            .chartYScale(domain: yDomain)
            .chartPlotStyle { $0.background(Color.clear) }
        }
    }
}

#if DEBUG
// Preview for SparklineView
struct SparklineView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            // Single series sparkline
            SparklineView(
                data: [10, 20, 15, 30, 25, 40, 35, 50, 45, 60],
                lineColor: .blue,
                lineWidth: 2
            )
            .frame(height: 40)
            .padding()
            
            // Multi-series sparkline
            MultiSeriesSparklineView(
                series: [
                    (data: [10, 15, 20, 25, 30, 35, 40], color: .red),
                    (data: [5, 10, 15, 20, 15, 10, 5], color: .blue)
                ],
                lineWidth: 2
            )
            .frame(height: 40)
            .padding()
        }
        .previewLayout(.sizeThatFits)
    }
}
#endif