import os
import SwiftUI

/// Accent colour (Einstellungen › Aussehen, docs/DARSTELLUNG_UI.md). Every accent has its own
/// shades for light and dark, so lines reach 3:1 and text 4.5:1 on the graphite surfaces.
enum DesignAccent: String, CaseIterable, Identifiable {
    case purple, sea, forest, bordeaux, orange, sun

    static let key = "appearance.accent"
    static let standard = DesignAccent.sea
    var id: String { rawValue }

    var title: String {
        switch self {
        case .purple: String(localized: "Lila")
        case .sea: String(localized: "Meeresblau")
        case .forest: String(localized: "Waldgrün")
        case .bordeaux: String(localized: "Bordeauxrot")
        case .orange: String(localized: "Orange")
        case .sun: String(localized: "Sonnengelb")
        }
    }

    /// Fill of buttons and switches that are on.
    var fill: ThemeShade {
        switch self {
        case .purple: ThemeShade(light: "#6F3FBF", dark: "#B592F6")
        case .sea: ThemeShade(light: "#0B6898", dark: "#52B4E2")
        case .forest: ThemeShade(light: "#22683A", dark: "#82B86C")
        case .bordeaux: ThemeShade(light: "#90183A", dark: "#EA7C94")
        case .orange: ThemeShade(light: "#C45108", dark: "#F78D40")
        case .sun: ThemeShade(light: "#F7B500", dark: "#FFC72E")
        }
    }

    /// Text on `fill`.
    var onFill: ThemeShade {
        switch self {
        case .purple: ThemeShade(light: "#FFFFFF", dark: "#1B1228")
        case .sea: ThemeShade(light: "#FFFFFF", dark: "#06202D")
        case .forest: ThemeShade(light: "#FFFFFF", dark: "#10200A")
        case .bordeaux: ThemeShade(light: "#FFFFFF", dark: "#2E0812")
        case .orange: ThemeShade(light: "#FFFFFF", dark: "#2A1404")
        case .sun: ThemeShade(light: "#2A1E00", dark: "#2A1E00")
        }
    }

    /// Links, symbols and chart lines: the fill, darker for yellow and orange on white.
    var line: ThemeShade {
        switch self {
        case .sun: ThemeShade(light: "#8A6100", dark: "#FFC72E")
        case .orange: ThemeShade(light: "#B24705", dark: "#F78D40")
        default: fill
        }
    }

    /// The fill mixed into the list's surface.
    var selection: ThemeShade {
        let list = Theme.surfaces(.neutral).row
        let share = self == .sun ? (0.24, 0.16) : (0.17, 0.22)
        return ThemeShade(light: Self.mix(fill.light, list.light, share.0), dark: Self.mix(fill.dark, list.dark, share.1))
    }

    var signal: ThemeShade {
        self == .orange || self == .sun ? Self.purple.fill : ThemeShade(light: "#E08A1E", dark: "#EFA13C")
    }

    var onSignal: ThemeShade {
        self == .orange || self == .sun ? Self.purple.onFill : ThemeShade(light: "#241500", dark: "#241500")
    }

    /// `share` of `a` over `b`.
    static func mix(_ a: String, _ b: String, _ share: Double) -> String {
        let (x, y) = (ReadableColor.rgb(a), ReadableColor.rgb(b))
        return ReadableColor.hexString(x.0 * share + y.0 * (1 - share), x.1 * share + y.1 * (1 - share), x.2 * share + y.2 * (1 - share))
    }

    /// Read when a colour is drawn, also off the main thread.
    static var current: DesignAccent {
        (LaunchOptions.current.design ?? UserDefaults.standard.string(forKey: key)).flatMap(DesignAccent.init) ?? .standard
    }

    /// A colour that follows the chosen accent and the appearance when drawn.
    static func color(_ shade: KeyPath<DesignAccent, ThemeShade> & Sendable) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
                .map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
            let s = current[keyPath: shade]
            return NSColor(Color(hex: dark ? s.dark : s.light))
        })
        #else
        Color(uiColor: UIColor { traits in
            let s = current[keyPath: shade]
            return UIColor(Color(hex: traits.userInterfaceStyle == .dark ? s.dark : s.light))
        })
        #endif
    }
}

/// Carries designs of earlier versions over to light/dark and an accent, once. The own design
/// (`appearance.custom`) stays stored but is no longer offered.
enum DesignMigration {
    static func run(_ d: UserDefaults = .standard) {
        #if os(macOS)
        // settings whose controls are gone: the old value must not stay in force unseen
        for key in [BookingListStyle.tableKey, HeaderBand.defaultsKey, BalanceBarUnit.defaultsKey, ViewLayout.statisticsKey, AppSurfaceStyle.defaultsKey,
                    AppModel.categorySumsFollowAccountFilterKey] { d.removeObject(forKey: key) }
        #endif
        let old = d.string(forKey: AppAppearance.defaultsKey) ?? ""
        let tone = d.string(forKey: "appearance.tone") ?? ""
        if let saved = d.string(forKey: DesignAccent.key), DesignAccent(rawValue: saved) == nil {
            d.set(accent(of: saved).rawValue, forKey: DesignAccent.key)
        }
        guard !old.isEmpty, AppAppearance(rawValue: old) == nil else { return }
        switch old {
        case "composed":
            d.set((tone == "dark" ? AppAppearance.dark : tone == "automatic" || tone.isEmpty ? .system : .light).rawValue,
                  forKey: AppAppearance.defaultsKey)
        case "custom":
            let json = d.string(forKey: "appearance.custom") ?? ""
            d.set((json.contains("\"dark\":true") ? AppAppearance.dark : .light).rawValue, forKey: AppAppearance.defaultsKey)
        default:
            d.set((old.hasSuffix("Dark") ? AppAppearance.dark : .light).rawValue, forKey: AppAppearance.defaultsKey)
            d.set(accent(of: old.replacingOccurrences(of: "Dark", with: "")).rawValue, forKey: DesignAccent.key)
        }
    }

    private static func accent(of old: String) -> DesignAccent {
        switch old {
        case "purple": .purple
        case "green", "sage": .forest
        case "yellow", "ochre": .sun
        case "orange": .orange
        default: .standard
        }
    }
}
