//
//  ProcessActions.swift
//  Mac Stats
//
//  The right-click menu on the dropdown's process rows, and click-to-copy for
//  values such as IP addresses and the serial number.
//

import SwiftUI
import AppKit
import Darwin

// MARK: - Process actions

enum ProcessActions {
    /// Processes that must never be offered for quitting: the kernel, launchd, and Mac Stats itself.
    static func canSignal(_ pid: Int32) -> Bool {
        pid > 1 && pid != ProcessInfo.processInfo.processIdentifier
    }

    /// Asks the process to quit: the normal app quit for apps (so they can save
    /// documents), SIGTERM for everything else.
    static func quit(_ pid: Int32) {
        guard canSignal(pid) else { return }
        if let app = NSRunningApplication(processIdentifier: pid), app.terminate() { return }
        send(SIGTERM, to: pid)
    }

    static func forceQuit(_ pid: Int32) {
        guard canSignal(pid) else { return }
        send(SIGKILL, to: pid)
    }

    /// Mac Stats runs as the logged-in user, so signalling a root or system
    /// process fails; beep so the click isn't silently ignored.
    private static func send(_ signal: Int32, to pid: Int32) {
        if kill(pid, signal) != 0 {
            NSSound.beep()
        }
    }

    static func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }
}

private struct ProcessContextMenu: ViewModifier {
    let pid: Int32
    let name: String

    func body(content: Content) -> some View {
        content
            // Makes the whole row, including its empty space, respond to a right-click.
            .contentShape(Rectangle())
            .contextMenu {
                if ProcessActions.canSignal(pid) {
                    Button("Quit \(name)") { ProcessActions.quit(pid) }
                    Button("Force Quit \(name)", role: .destructive) { ProcessActions.forceQuit(pid) }
                    Divider()
                }
                Button("Open Activity Monitor") { ProcessActions.openActivityMonitor() }
                Divider()
                Button("Copy Name") { ProcessActions.copy(name) }
                if pid > 0 {
                    Button("Copy PID (\(String(pid)))") { ProcessActions.copy(String(pid)) }
                }
            }
    }
}

extension View {
    /// Adds Quit, Force Quit, Open Activity Monitor, and copy actions on right-click.
    func processActions(pid: Int32, name: String) -> some View {
        modifier(ProcessContextMenu(pid: pid, name: name))
    }
}

// MARK: - Click to copy

/// A value that copies itself to the clipboard when clicked, with a brief
/// "Copied" confirmation in place of the value.
struct CopyableValue<Label: View>: View {
    let value: String
    /// What is being copied, for the tooltip and VoiceOver ("Copy Local IP").
    let name: String
    @ViewBuilder var label: () -> Label

    @State private var justCopied = false
    @State private var isHovering = false

    var body: some View {
        Button {
            ProcessActions.copy(value)
            justCopied = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.2))
                justCopied = false
            }
        } label: {
            HStack(spacing: 4) {
                label()
                    .opacity(justCopied ? 0.35 : 1)
                Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(justCopied ? Color.green : Color.secondary)
                    .opacity(justCopied || isHovering ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(justCopied ? "Copied" : "Click to copy")
        .accessibilityLabel("Copy \(name)")
        .accessibilityValue(value)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: justCopied)
    }
}
