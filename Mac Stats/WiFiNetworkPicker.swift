//
//  WiFiNetworkPicker.swift
//  Mac Stats
//
//  "Change Network" on the dropdown's Wi-Fi card: scans for nearby networks and
//  joins the one you pick.
//
//  macOS will not join a secured network for an app without being handed the
//  password, even a network the Mac already knows. So the password comes from,
//  in order: what you type, Mac Stats' own keychain item from an earlier join,
//  or the Mac's saved Wi-Fi password in the System keychain — which macOS
//  guards with an administrator prompt. A password that works is kept in Mac
//  Stats' keychain, so switching back to that network later is one click.
//
//  Enterprise (802.1X) networks and captive portals are left to System Settings.
//

import SwiftUI
import CoreWLAN
import Security

struct WiFiNetworkOption: Identifiable, Equatable {
    enum Security: Equatable {
        case open, password, enterprise
    }

    var id: String { ssid }
    let ssid: String
    let rssi: Int
    let band: String
    let security: Security
    /// The Mac has joined this network before (it is in the preferred list).
    let isKnown: Bool
    var isCurrent: Bool

    /// 0...1, for the signal glyph.
    var quality: Double { min(max(Double(rssi + 90) / 50, 0), 1) }
}

final class WiFiNetworkSwitcher: ObservableObject {
    struct Message: Equatable {
        let text: String
        let isError: Bool
    }

    @Published private(set) var networks: [WiFiNetworkOption] = []
    @Published private(set) var isScanning = false
    @Published private(set) var joiningSSID: String?
    /// The network whose row is showing a password field.
    @Published var passwordPromptSSID: String?
    @Published private(set) var message: Message?

    /// Called on the main queue after a join attempt changes the connection.
    var onConnectionChanged: () -> Void = {}

    // CoreWLAN calls block (a scan takes seconds), so they run here, one at a time.
    private let queue = DispatchQueue(label: "MacStats.WiFiNetworkSwitcher", qos: .userInitiated)
    /// Scan results by SSID, strongest access point for each. Touched only on `queue`.
    private var scanned: [String: CWNetwork] = [:]

    private static func keychainKey(_ ssid: String) -> String { "wifi-password:\(ssid)" }

    // MARK: Scanning

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.performScan()
            DispatchQueue.main.async {
                self.isScanning = false
                if let options = result.options { self.networks = options }
                // A scan result doesn't replace a join error the user hasn't read yet.
                if result.message != nil || self.message?.isError != true {
                    self.message = result.message
                }
            }
        }
    }

    private func performScan() -> (options: [WiFiNetworkOption]?, message: Message?) {
        guard let interface = CWWiFiClient.shared().interface() else {
            return (nil, Message(text: "This Mac has no Wi-Fi interface.", isError: true))
        }
        guard interface.powerOn() else {
            return ([], Message(text: "Wi-Fi is turned off.", isError: false))
        }

        let found: Set<CWNetwork>
        do {
            found = try interface.scanForNetworks(withSSID: nil)
        } catch {
            return (nil, Message(text: "Couldn't scan for networks: \(error.localizedDescription)", isError: true))
        }

        let currentSSID = interface.ssid()
        var known = Set<String>()
        if let profiles = interface.configuration()?.networkProfiles.array as? [CWNetworkProfile] {
            known = Set(profiles.compactMap(\.ssid))
        }

        // One entry per network name, represented by its strongest access point.
        var strongest: [String: CWNetwork] = [:]
        for network in found {
            guard let ssid = network.ssid, !ssid.isEmpty else { continue }
            if let existing = strongest[ssid], existing.rssiValue >= network.rssiValue { continue }
            strongest[ssid] = network
        }
        scanned = strongest

        // Names are withheld from apps without Location access.
        if strongest.isEmpty && !found.isEmpty {
            return ([], Message(text: "Network names are hidden. Allow Location access for Mac Stats in System Settings › Privacy & Security.", isError: true))
        }

        let options = strongest.map { ssid, network in
            WiFiNetworkOption(ssid: ssid, rssi: network.rssiValue,
                              band: Self.bandName(network.wlanChannel?.channelBand),
                              security: Self.security(of: network),
                              isKnown: known.contains(ssid),
                              isCurrent: ssid == currentSSID)
        }
        .sorted { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            if lhs.isKnown != rhs.isKnown { return lhs.isKnown }
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            return lhs.ssid.localizedCaseInsensitiveCompare(rhs.ssid) == .orderedAscending
        }
        return (options, options.isEmpty ? Message(text: "No networks found.", isError: false) : nil)
    }

    private static func bandName(_ band: CWChannelBand?) -> String {
        switch band {
        case .band2GHz: return "2.4 GHz"
        case .band5GHz: return "5 GHz"
        case .band6GHz: return "6 GHz"
        default: return ""
        }
    }

    private static func security(of network: CWNetwork) -> WiFiNetworkOption.Security {
        let enterprise: [CWSecurity] = [.dynamicWEP, .wpaEnterprise, .wpaEnterpriseMixed,
                                        .wpa2Enterprise, .wpa3Enterprise, .enterprise]
        if enterprise.contains(where: network.supportsSecurity) { return .enterprise }
        if network.supportsSecurity(.none) { return .open }
        return .password
    }

    // MARK: Joining

    /// Joins a network. Pass `password` when the user has typed one; otherwise a
    /// saved password is looked for, and the row asks for one if none is found.
    func join(_ option: WiFiNetworkOption, password typed: String? = nil) {
        guard joiningSSID == nil, !option.isCurrent, option.security != .enterprise else { return }
        joiningSSID = option.ssid
        message = nil

        queue.async { [weak self] in
            guard let self else { return }
            let outcome = self.performJoin(option, typed: typed)
            DispatchQueue.main.async {
                self.joiningSSID = nil
                switch outcome {
                case .joined:
                    self.passwordPromptSSID = nil
                    self.networks = self.networks.map { network in
                        var network = network
                        network.isCurrent = network.ssid == option.ssid
                        return network
                    }
                    self.message = Message(text: "Joined \(option.ssid).", isError: false)
                case .needsPassword(let reason):
                    self.passwordPromptSSID = option.ssid
                    self.message = reason.map { Message(text: $0, isError: true) }
                case .failed(let reason):
                    self.message = Message(text: reason, isError: true)
                }
                self.onConnectionChanged()
            }
        }
    }

    private enum JoinOutcome {
        case joined
        case needsPassword(String?)
        case failed(String)
    }

    private func performJoin(_ option: WiFiNetworkOption, typed: String?) -> JoinOutcome {
        guard let interface = CWWiFiClient.shared().interface() else {
            return .failed("This Mac has no Wi-Fi interface.")
        }
        guard let network = scanned[option.ssid] else {
            return .failed("\(option.ssid) is no longer in range. Scan again.")
        }

        if option.security == .open {
            do {
                try interface.associate(to: network, password: nil)
                return .joined
            } catch {
                return .failed("Couldn't join \(option.ssid): \(error.localizedDescription)")
            }
        }

        enum Source { case typed, macStats, system }
        let key = Self.keychainKey(option.ssid)
        let password: String
        let source: Source
        if let typed, !typed.isEmpty {
            (password, source) = (typed, .typed)
        } else if let saved = KeychainHelper.load(key: key) {
            (password, source) = (saved, .macStats)
        } else if option.isKnown, let saved = Self.systemWiFiPassword(for: option.ssid) {
            (password, source) = (saved, .system)
        } else {
            return .needsPassword(nil)
        }

        do {
            try interface.associate(to: network, password: password)
            if source != .macStats { KeychainHelper.save(key: key, value: password) }
            return .joined
        } catch {
            switch source {
            case .macStats:
                // The network's password has changed since Mac Stats saved it.
                KeychainHelper.delete(key: key)
                return .needsPassword("The saved password for \(option.ssid) no longer works.")
            case .typed:
                return .needsPassword("Couldn't join \(option.ssid). Check the password.")
            case .system:
                return .needsPassword("Couldn't join \(option.ssid) with the Mac's saved password.")
            }
        }
    }

    /// The Wi-Fi password macOS saved when this Mac first joined the network. It
    /// lives in the System keychain, so macOS shows an administrator prompt before
    /// releasing it; nil if the user cancels or there is no such item.
    private static func systemWiFiPassword(for ssid: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "AirPort",
            kSecAttrAccount as String: ssid,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let password = String(data: data, encoding: .utf8), !password.isEmpty else { return nil }
        return password
    }
}

// MARK: - View

struct WiFiNetworkPicker: View {
    @ObservedObject var switcher: WiFiNetworkSwitcher
    /// Debug snapshots open it expanded; normally it starts collapsed.
    var startsExpanded = false
    /// Off where the list is opened by a button of its own (the sidebar style).
    var showsHeader = true

    @State private var isExpanded = false
    @State private var password = ""
    @FocusState private var passwordFocused: Bool

    private static let maxRows = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHeader {
                Divider().opacity(0.4)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { isExpanded.toggle() }
                    if isExpanded { switcher.scan() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: Theme.FontSize.caption, weight: .medium))
                        Text("Change Network")
                            .font(.system(size: Theme.FontSize.label, weight: .medium))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, Theme.Spacing.sm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            }

            if isExpanded {
                networkList
                    .padding(.horizontal, showsHeader ? Theme.Spacing.md : 0)
                    .padding(.bottom, showsHeader ? Theme.Spacing.md : 0)
            }
        }
        .onAppear {
            if startsExpanded && !isExpanded {
                isExpanded = true
                switcher.scan()
            }
        }
    }

    private var networkList: some View {
        VStack(alignment: .leading, spacing: 2) {
            if switcher.networks.isEmpty && switcher.isScanning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning…")
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, Theme.Spacing.xs)
            }

            ForEach(switcher.networks.prefix(Self.maxRows)) { network in
                row(network)
                if switcher.passwordPromptSSID == network.ssid {
                    passwordEntry(network)
                }
            }

            if let message = switcher.message {
                Text(message.text)
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(message.isError ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Theme.Spacing.xs)
            }

            HStack {
                Text("A network this Mac already knows may ask for your Mac password once, to read its saved Wi-Fi password.")
                    .font(.system(size: Theme.FontSize.caption))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Spacing.sm)
                Button {
                    switcher.scan()
                } label: {
                    if switcher.isScanning {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: Theme.FontSize.label, weight: .medium))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .disabled(switcher.isScanning)
                .help("Scan again")
                .accessibilityLabel("Scan again")
            }
            .padding(.top, Theme.Spacing.sm)
        }
    }

    private func row(_ network: WiFiNetworkOption) -> some View {
        let isJoining = switcher.joiningSSID == network.ssid
        let unavailable = network.security == .enterprise
        return Button {
            password = ""
            if switcher.passwordPromptSSID != network.ssid { switcher.passwordPromptSSID = nil }
            switcher.join(network)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "wifi", variableValue: network.quality)
                    .font(.system(size: Theme.FontSize.body))
                    .frame(width: 18)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 0) {
                    Text(network.ssid)
                        .font(.system(size: Theme.FontSize.label, weight: network.isCurrent ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if unavailable {
                        Text("Join in System Settings")
                            .font(.system(size: Theme.FontSize.caption))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: Theme.Spacing.sm)

                // The connected band is on the card above; a scan only knows the
                // strongest access point's band, which may be a different one.
                if !network.band.isEmpty && !network.isCurrent {
                    Text(network.band)
                        .font(.system(size: Theme.FontSize.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                if network.security != .open {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Group {
                    if isJoining {
                        ProgressView().controlSize(.small)
                    } else if network.isCurrent {
                        Image(systemName: "checkmark")
                            .font(.system(size: Theme.FontSize.caption, weight: .bold))
                            .foregroundStyle(.green)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 16, height: 16)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.small + 2, style: .continuous)
                    .fill(network.isCurrent ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The connected network isn't clickable, but shouldn't look disabled.
        .allowsHitTesting(!network.isCurrent)
        .disabled(unavailable || (switcher.joiningSSID != nil && !network.isCurrent))
        .opacity(unavailable ? 0.6 : 1)
        .accessibilityLabel(network.ssid)
        .accessibilityValue(accessibilityValue(network))
        .accessibilityHint(network.isCurrent || unavailable ? "" : "Joins this network")
    }

    private func accessibilityValue(_ network: WiFiNetworkOption) -> String {
        var parts: [String] = []
        if network.isCurrent { parts.append("connected") }
        parts.append("signal \(Int(network.quality * 100)) percent")
        if !network.band.isEmpty { parts.append(network.band) }
        switch network.security {
        case .open:       parts.append("open network")
        case .password:   parts.append("password protected")
        case .enterprise: parts.append("enterprise network, join in System Settings")
        }
        return parts.joined(separator: ", ")
    }

    private func passwordEntry(_ network: WiFiNetworkOption) -> some View {
        HStack(spacing: 6) {
            SecureField("Password for \(network.ssid)", text: $password)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .focused($passwordFocused)
                .onSubmit { submit(network) }
            Button("Join") { submit(network) }
                .controlSize(.small)
                .disabled(password.isEmpty || switcher.joiningSSID != nil)
            Button("Cancel") {
                password = ""
                switcher.passwordPromptSSID = nil
            }
            .controlSize(.small)
        }
        .padding(.leading, 26)
        .padding(.bottom, Theme.Spacing.xs)
        .onAppear { passwordFocused = true }
    }

    private func submit(_ network: WiFiNetworkOption) {
        guard !password.isEmpty else { return }
        switcher.join(network, password: password)
        password = ""
    }
}
