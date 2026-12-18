import Foundation

/// A second, separately installed copy of the app for trying a newer build next to the
/// normal one (bundle id ending in `.test`, e.g. „GiroCrab Test“; `.test2` is „GiroCrab Test 2“, apart from both). It keeps its own
/// vault folder and its own keychain items, so it can never open, change or re-key the
/// normal app's vault. Data comes over via „Tresor sichern …“ / „Tresor wiederherstellen …“.
/// Release bundle ids, paths and keychain items stay exactly as they were.
enum AppVariant {
    /// "" for the release, else "test", "test2" …
    static let suffix: String = suffix(bundleID: Bundle.main.bundleIdentifier)
    static let isTest: Bool = !suffix.isEmpty

    /// The folder under Application Support.
    static var folderName: String { folderName(suffix: suffix) }

    /// A keychain service name, separate for each test copy.
    static func keychainService(_ name: String) -> String { keychainService(name, suffix: suffix) }

    static func suffix(bundleID: String?) -> String {
        guard let last = bundleID?.split(separator: ".").last.map(String.init), last.hasPrefix("test"),
              last.dropFirst(4).allSatisfy({ ("0"..."9").contains($0) }) else { return "" }
        return last
    }

    static func isTest(bundleID: String?) -> Bool { !suffix(bundleID: bundleID).isEmpty }

    /// A test copy's folder is the running copy's own one.
    static func folderName(isTest: Bool) -> String {
        folderName(suffix: !isTest ? "" : suffix.isEmpty ? "test" : suffix)
    }

    static func folderName(suffix: String) -> String {
        guard !suffix.isEmpty else { return "GiroCrab" }
        let number = suffix.dropFirst(4)
        return number.isEmpty ? "GiroCrab Test" : "GiroCrab Test \(number)"
    }

    static func keychainService(_ name: String, suffix: String) -> String { suffix.isEmpty ? name : "\(name).\(suffix)" }
}
