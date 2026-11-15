//
//  StatsHistoryLogger.swift
//  Mac Stats
//
//  Logs a rolling history of key stats to a small CSV file in Application
//  Support, independent of whether any window or the dropdown is open, so
//  you can look back at today's (or last week's) CPU/thermal/power trend
//  even after quitting and relaunching. Runs for the lifetime of the app —
//  call start() once at launch — and trims itself to a bounded row count.
//

import Foundation
import AppKit
import UniformTypeIdentifiers
import Observation

@Observable
final class StatsHistoryLogger {

    private(set) var rowCount: Int = 0
    private(set) var fileURL: URL

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private weak var systemMonitor: SystemMonitor?
    @ObservationIgnored private var sampleCounterSinceTrim = 0

    private static let sampleInterval: TimeInterval = 60.0
    /// ~14 days of once-a-minute samples.
    private static let maxRows = 20_160
    private static let trimCheckStride = 200
    private static let header = "timestamp,cpu_percent,memory_percent,disk_percent,cpu_temp_c,fan_rpm,power_watts,battery_percent\n"

    init() {
        let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let appDir = supportDir.appendingPathComponent("Mac Stats", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        let url = appDir.appendingPathComponent("stats_history.csv")

        if !FileManager.default.fileExists(atPath: url.path) {
            try? Self.header.write(to: url, atomically: true, encoding: .utf8)
        }
        fileURL = url
        rowCount = Self.countDataRows(at: url)
    }

    // MARK: Lifecycle — runs for the whole app session, not gated by any view

    func start(monitor: SystemMonitor) {
        systemMonitor = monitor
        #if DEBUG
        // A snapshot run sits beside the installed app; don't log duplicate rows.
        if CommandLine.arguments.contains("--snapshots") { return }
        #endif
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.sampleInterval, repeats: true) { [weak self] _ in
            self?.appendSample()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: Sampling

    private func appendSample() {
        guard let monitor = systemMonitor, monitor.initialDataLoaded else { return }

        let timestamp = ISO8601DateFormatter().string(from: Date())
        let memPercent = monitor.memoryUsage.total > 0
            ? (monitor.memoryUsage.used / monitor.memoryUsage.total) * 100.0 : 0
        let diskPercent = monitor.diskUsage.total > 0
            ? ((monitor.diskUsage.total - monitor.diskUsage.free) / monitor.diskUsage.total) * 100.0 : 0
        let batteryField = monitor.batteryInfo.present ? String(format: "%.0f", monitor.batteryInfo.chargeLevel) : ""

        let row = [
            timestamp,
            String(format: "%.1f", monitor.cpuUsage),
            String(format: "%.1f", memPercent),
            String(format: "%.1f", diskPercent),
            String(format: "%.1f", monitor.cpuTemperature),
            String(format: "%.0f", monitor.fanInfo.rpm),
            String(format: "%.1f", monitor.powerConsumptionInfo.totalSystemPower),
            batteryField
        ].joined(separator: ",") + "\n"

        let url = fileURL
        Task.detached(priority: .background) {
            guard let data = row.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: url)
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.rowCount += 1
                self.sampleCounterSinceTrim += 1
                if self.sampleCounterSinceTrim >= Self.trimCheckStride {
                    self.sampleCounterSinceTrim = 0
                    self.trimIfNeeded()
                }
            }
        }
    }

    private func trimIfNeeded() {
        let url = fileURL
        Task.detached(priority: .background) { [weak self] in
            guard let self else { return }
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { return }
            var lines = content.split(separator: "\n", omittingEmptySubsequences: true)
            guard let header = lines.first else { return }
            let dataLines = lines.dropFirst()
            guard dataLines.count > Self.maxRows else { return }

            let trimmed = dataLines.suffix(Self.maxRows)
            lines = [header] + Array(trimmed)
            let newContent = lines.joined(separator: "\n") + "\n"
            try? newContent.write(to: url, atomically: true, encoding: .utf8)

            await MainActor.run {
                self.rowCount = trimmed.count
            }
        }
    }

    // MARK: Access

    /// Reveals the CSV file in Finder so it can be opened in Numbers/Excel directly.
    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    /// Copies the current history to a location the user picks via a save panel.
    func exportCopy(completion: @escaping (URL?) -> Void) {
        let panel = NSSavePanel()
        panel.title = "Export Stats History"
        panel.nameFieldStringValue = "MacStatsHistory.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.begin { [fileURL] response in
            guard response == .OK, let destination = panel.url else {
                completion(nil)
                return
            }
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: fileURL, to: destination)
                completion(destination)
            } catch {
                completion(nil)
            }
        }
    }

    private static func countDataRows(at url: URL) -> Int {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        let lineCount = content.split(separator: "\n", omittingEmptySubsequences: true).count
        return max(0, lineCount - 1) // minus header
    }
}
