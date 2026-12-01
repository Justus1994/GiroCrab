import Foundation

/// A second, separately installed copy of the app for trying a newer build next to the
/// normal one (bundle id ending in `.test`, shown as „GiroCrab Test“). It keeps its own
/// vault folder and its own keychain items, so it can never open, change or re-key the
/// normal app's vault. Data comes over via „Tresor sichern …“ / „Tresor wiederherstellen …“.
enum AppVariant {
    static let isTest: Bool = Bundle.main.bundleIdentifier?.hasSuffix(".test") == true

    /// The folder under Application Support.
    static var folderName: String { isTest ? "GiroCrab Test" : "GiroCrab" }

    /// A keychain service name, separate for the test copy.
    static func keychainService(_ name: String) -> String { isTest ? name + ".test" : name }
}
