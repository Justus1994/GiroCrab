import SwiftUI

/// App-wide appearance (GitHub #388): follow the system, force light/dark, a light or dark design
/// with one accent colour, a calm design, or the user's own design (Einstellungen › Darstellung).
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark
    case yellow
    case green
    case orange
    case purple
    case yellowDark
    case greenDark
    case orangeDark
    case purpleDark
    case classic
    case sage
    case ochre
    /// Grundton + Akzentfarbe (`DesignTone`, `DesignAccentChoice`).
    case composed
    case custom

    static let defaultsKey = "appearance"
    var id: String { rawValue }

    /// The sections of the picker: system appearances, light designs, dark designs, calm designs,
    /// the own design.
    static let groups: [[AppAppearance]] = [
        [.system, .light, .dark],
        [.yellow, .green, .orange, .purple],
        [.yellowDark, .greenDark, .orangeDark, .purpleDark],
        [.classic, .sage, .ochre],
        [.composed],
        [.custom],
    ]

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Hell")
        case .dark: String(localized: "Dunkel")
        case .yellow: String(localized: "Gelb hell")
        case .green: String(localized: "Grün hell")
        case .orange: String(localized: "Orange hell")
        case .purple: String(localized: "Lila hell")
        case .yellowDark: String(localized: "Gelb dunkel")
        case .greenDark: String(localized: "Grün dunkel")
        case .orangeDark: String(localized: "Orange dunkel")
        case .purpleDark: String(localized: "Lila dunkel")
        case .classic: String(localized: "Klassisch")
        case .sage: String(localized: "Salbei")
        case .ochre: String(localized: "Ocker")
        case .composed: String(localized: "Grundton und Akzent")
        case .custom: String(localized: "Eigenes Design")
        }
    }

    /// The design's colours; `nil` for System/Hell/Dunkel. `customJSON`: the saved own design.
    func colors(customJSON: String) -> DesignColors? {
        switch effective ?? .system {
        case .system, .light, .dark: nil
        case .yellow: .yellow
        case .green: .green
        case .orange: .orange
        case .purple: .purple
        case .yellowDark: .yellowDark
        case .greenDark: .greenDark
        case .orangeDark: .orangeDark
        case .purpleDark: .purpleDark
        case .classic: .classic
        case .sage: .sage
        case .ochre: .ochre
        case .composed: DesignColors.composedFromDefaults
        case .custom: DesignColors.custom(from: customJSON)
        }
    }

    /// The appearance in effect: `--design` for this launch, else the saved one. Screenshot launches
    /// without `--design` always follow the system (reproducible marketing shots).
    var effective: AppAppearance? {
        if let design = LaunchOptions.current.design { return AppAppearance(rawValue: design) ?? self }
        return LaunchOptions.current.screenshotPath == nil ? self : nil
    }

    /// For `.preferredColorScheme`; nil follows the system. A design brings its own base.
    var colorScheme: ColorScheme? {
        guard let appearance = effective else { return nil }
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        default:
            let json = UserDefaults.standard.string(forKey: DesignColors.customKey) ?? ""
            return appearance.colors(customJSON: json)?.dark == true ? .dark : .light
        }
    }
}
