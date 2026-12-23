//
//  PeerPasscode.swift
//  Mac Stats
//
//  The optional passcode for Remote Macs. The same one is typed on each Mac.
//  With it set, this Mac answers only requests that prove they know it, and the
//  readings are encrypted on the way.
//
//  The passcode itself is never kept or sent. A key is derived from it, slowly
//  so that guessing is expensive, and that key is stored in the Keychain.
//

import CommonCrypto
import CryptoKit
import Foundation
import Observation

/// The keys a passcode stands for, and the two things they are used for.
struct PeerKeys: Sendable {
    private let master: Data
    private let request: SymmetricKey
    private let readings: SymmetricKey

    init(master: Data) {
        self.master = master
        let root = SymmetricKey(data: master)
        request = HKDF<SHA256>.deriveKey(inputKeyMaterial: root, info: Data("request".utf8), outputByteCount: 32)
        readings = HKDF<SHA256>.deriveKey(inputKeyMaterial: root, info: Data("readings".utf8), outputByteCount: 32)
    }

    /// Takes a noticeable fraction of a second on purpose; call it off the main thread.
    init?(passcode: String) {
        // Every Mac has to arrive at the same key from the passcode alone, so the salt is fixed.
        let salt = Array("Mac Stats Remote Macs 1".utf8)
        let characters = passcode.precomposedStringWithCanonicalMapping.utf8.map { Int8(bitPattern: $0) }
        var derived = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), characters, characters.count, salt, salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &derived, derived.count)
        guard status == kCCSuccess else { return nil }
        self.init(master: Data(derived))
    }

    var stored: String { master.base64EncodedString() }

    init?(stored: String) {
        guard let data = Data(base64Encoded: stored), data.count == 32 else { return nil }
        self.init(master: data)
    }

    static func newNonce() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    /// Shows that whoever made this request knows the passcode.
    func proof(for nonce: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: nonce, using: request))
    }

    func isValid(proof: Data, for nonce: Data) -> Bool {
        nonce.count == 32 && HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: nonce, using: request)
    }

    /// Tied to the request's nonce, so an old answer can't be played back later.
    func seal(_ body: Data, for nonce: Data) -> Data? {
        try? ChaChaPoly.seal(body, using: readings, authenticating: nonce).combined
    }

    func open(_ sealed: Data, for nonce: Data) -> Data? {
        guard let box = try? ChaChaPoly.SealedBox(combined: sealed) else { return nil }
        return try? ChaChaPoly.open(box, using: readings, authenticating: nonce)
    }
}

/// The passcode in force on this Mac.
@MainActor
@Observable
final class PeerPasscode {
    static let shared = PeerPasscode()
    /// Whoever sees a request can test guesses against it on their own time, so a
    /// passcode has to be out of reach of guessing, not just inconvenient.
    static let minimumLength = 20
    /// A long run of the same few characters is still easy to guess.
    private static let minimumDistinct = 8

    static func isStrong(_ passcode: String) -> Bool {
        let typed = trimmed(passcode)
        return typed.count >= minimumLength && Set(typed).count >= minimumDistinct
    }

    /// A pasted passcode often brings a space or a line break with it.
    private static func trimmed(_ passcode: String) -> String {
        passcode.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 100 random bits, as four groups of five without the look-alikes l, o, 0 and 1.
    static func generate() -> String {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        var code = ""
        repeat {
            code = (0..<4).map { _ in String((0..<5).map { _ in alphabet.randomElement()! }) }.joined(separator: "-")
        } while !isStrong(code)
        return code
    }

    private static let keychainKey = "remoteMacsKey"

    /// Remembers that there should be a key, for when the Keychain can't be read.
    private static let expectedKey = "remoteMacsPasscodeSet"

    private(set) var isSet = false
    /// A passcode was set but its key couldn't be read. Nothing is shared until it
    /// is typed again or removed, rather than sharing without it.
    private(set) var isMissing = false
    /// This Mac is meant to have a passcode, whether or not it can be read.
    var isExpected: Bool { isSet || isMissing }

    /// Read by the sharing server and the fetches, off the main thread.
    nonisolated private static let lock = NSLock()
    nonisolated(unsafe) private static var current: PeerKeys?
    nonisolated(unsafe) private static var refusesAll = false
    nonisolated static var mustRefuse: Bool {
        lock.lock()
        defer { lock.unlock() }
        return refusesAll
    }
    nonisolated static var keys: PeerKeys? {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    private init() {
        #if DEBUG
        // Test runs take theirs from the command line and leave the Keychain alone.
        if DebugSnapshots.isActive {
            let arguments = CommandLine.arguments
            if let index = arguments.firstIndex(of: "--passcode"), index + 1 < arguments.count {
                use(PeerKeys(passcode: arguments[index + 1]), expected: true)
            } else if arguments.contains("--passcode-missing") {
                use(nil, expected: true)
            }
            return
        }
        #endif
        use(KeychainHelper.load(key: Self.keychainKey).flatMap(PeerKeys.init(stored:)),
            expected: UserDefaults.standard.bool(forKey: Self.expectedKey))
    }

    private func use(_ keys: PeerKeys?, expected: Bool) {
        Self.lock.lock()
        Self.current = keys
        Self.refusesAll = expected && keys == nil
        Self.lock.unlock()
        isSet = keys != nil
        isMissing = expected && keys == nil
    }

    /// False if the Keychain wouldn't keep it; the passcode in force is then unchanged.
    func set(_ passcode: String) async -> Bool {
        guard Self.isStrong(passcode) else { return false }
        let passcode = Self.trimmed(passcode)
        let derived = await Task.detached(priority: .userInitiated) { PeerKeys(passcode: passcode) }.value
        guard let derived else { return false }
        KeychainHelper.delete(key: Self.keychainKey)
        KeychainHelper.save(key: Self.keychainKey, value: derived.stored)
        guard KeychainHelper.load(key: Self.keychainKey) == derived.stored else {
            // Put back the one still in force, so a relaunch doesn't quietly drop it.
            if let old = Self.keys { KeychainHelper.save(key: Self.keychainKey, value: old.stored) }
            return false
        }
        UserDefaults.standard.set(true, forKey: Self.expectedKey)
        ProtectedPeers.forgetAll()
        use(derived, expected: true)
        return true
    }

    func remove() {
        KeychainHelper.delete(key: Self.keychainKey)
        UserDefaults.standard.set(false, forKey: Self.expectedKey)
        ProtectedPeers.forgetAll()
        use(nil, expected: false)
    }
}

/// The Macs that have answered with the passcode, by service name or address,
/// installation ID and computer name. An answer without it under any of those is
/// refused, so another device can't take a protected Mac's place. Starts over
/// when this Mac's passcode is set or removed.
@MainActor
enum ProtectedPeers {
    private static let defaultsKey = "remoteMacsProtected"
    private static var known = Set(UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [])

    private static func marks(_ peerID: String, _ stats: PeerStats) -> Set<String> {
        var marks: Set = ["peer:\(peerID)", "name:\(stats.name.lowercased())"]
        if let id = stats.id { marks.insert("id:\(id)") }
        return marks
    }

    static func remember(_ peerID: String, _ stats: PeerStats) {
        let marks = marks(peerID, stats)
        guard !marks.isSubset(of: known) else { return }
        known.formUnion(marks)
        UserDefaults.standard.set(known.sorted(), forKey: defaultsKey)
    }

    static func contains(_ peerID: String, _ stats: PeerStats) -> Bool {
        !known.isDisjoint(with: marks(peerID, stats))
    }

    static func forgetAll() {
        known = []
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
