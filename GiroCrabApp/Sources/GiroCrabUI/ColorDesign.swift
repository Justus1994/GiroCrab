import os
import SwiftUI

/// A colour design (Einstellungen › Darstellung): the three main columns, the text and the accent, as
/// `#RRGGBB`. The light accent designs and the user's own design share it.
struct DesignColors: Codable, Equatable {
    /// `true` = built on the dark appearance (system controls, the other `Theme` colours).
    var dark: Bool
    var sidebar: String
    var list: String
    var inspector: String
    var text: String
    var accent: String

    /// Starting points of the own design: the colours of Hell and Dunkel (`Theme`, `AccentColor`).
    static let light = DesignColors(dark: false, sidebar: "#F3F4F6", list: "#FFFFFF", inspector: "#FFFFFF",
                                    text: "#0F172A", accent: "#2563EB")
    static let dark = DesignColors(dark: true, sidebar: "#0B1220", list: "#1E1E1E", inspector: "#1E1E1E",
                                   text: "#F1F5F9", accent: "#3B82F6")
    /// Light designs with one accent each: white list, the other columns barely tinted towards the
    /// accent, warm near-black text; every accent stays readable as text (≥ 4.5:1 on all columns).
    static let yellow = accented(sidebar: "#FBF8EE", inspector: "#FDFCF8", accent: "#A16207")
    static let green = accented(sidebar: "#F1F6F2", inspector: "#FAFCFA", accent: "#15803D")
    static let orange = accented(sidebar: "#FBF4EF", inspector: "#FDFAF8", accent: "#C2410C")
    static let purple = accented(sidebar: "#F5F2FA", inspector: "#FBFAFD", accent: "#7E22CE")

    /// The same accents on dark: near-black list, the other columns barely tinted, the accent lighter
    /// so it stays bright (≥ 4.5:1 on all columns).
    static let yellowDark = accented(sidebar: "#1E1B12", inspector: "#23201A", accent: "#FACC15", dark: true)
    static let greenDark = accented(sidebar: "#131C16", inspector: "#1A221C", accent: "#4ADE80", dark: true)
    static let orangeDark = accented(sidebar: "#1F1813", inspector: "#241D18", accent: "#FB923C", dark: true)
    static let purpleDark = accented(sidebar: "#1A1622", inspector: "#211C29", accent: "#C084FC", dark: true)

    /// Calm light designs: every column its own soft tone, one quiet accent (≥ 4.5:1 on all columns).
    /// Klassisch: cool grey and white with blue; Salbei: soft green-grey; Ocker: warm off-white.
    static let classic = DesignColors(dark: false, sidebar: "#F5F5F7", list: "#FFFFFF", inspector: "#FBFBFD",
                                      text: "#1D1D1F", accent: "#0066CC")
    static let sage = DesignColors(dark: false, sidebar: "#EDF1EC", list: "#FBFCFA", inspector: "#F4F6F2",
                                   text: "#1F2A22", accent: "#2F6B4F")
    static let ochre = DesignColors(dark: false, sidebar: "#F2EDE6", list: "#FFFFFF", inspector: "#F8F5F0",
                                    text: "#222222", accent: "#8A5A00")

    private static func accented(sidebar: String, inspector: String, accent: String, dark: Bool = false) -> DesignColors {
        DesignColors(dark: dark, sidebar: sidebar, list: dark ? "#18181B" : "#FFFFFF", inspector: inspector,
                     text: dark ? "#F5F5F4" : "#1C1917", accent: accent)
    }

    /// Start of the own design before the user changed anything.
    static let customDefault = light

    static let customKey = "appearance.custom"

    /// The saved own design; the default when none is saved or it cannot be read.
    static func custom(from json: String) -> DesignColors {
        guard let data = json.data(using: .utf8),
              let saved = try? JSONDecoder().decode(DesignColors.self, from: data) else { return customDefault }
        return saved
    }

    /// The JSON `custom(from:)` reads back.
    var json: String {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The column backgrounds, by name, for the contrast check.
    var backgrounds: [(name: String, hex: String)] {
        [(String(localized: "Seitenleiste"), sidebar), (String(localized: "Buchungsliste"), list),
         (String(localized: "Inspektor"), inspector)]
    }

    /// Backgrounds on which the text falls below 4.5:1 (WCAG AA), by name.
    var unreadableBackgrounds: [String] {
        backgrounds.filter { ReadableColor.contrast(text, $0.hex) < 4.5 }.map(\.name)
    }
}

/// The accent of the active colour design for `Theme.accent` / `Theme.selection`, which resolve it
/// when drawn (also off the main thread); `nil` = the app's accent colour.
enum DesignAccent {
    private static let hex = OSAllocatedUnfairLock<String?>(initialState: nil)

    static func set(_ new: String?) { hex.withLock { $0 = new } }
    static var current: String? { hex.withLock { $0 } }

    #if os(macOS)
    static var nsColor: NSColor? { current.map { NSColor(Color(hex: $0)) } }
    #else
    static var uiColor: UIColor? { current.map { UIColor(Color(hex: $0)) } }
    #endif
}

extension EnvironmentValues {
    /// The design's colours; `nil` = System/Hell/Dunkel with the system surfaces.
    @Entry var designColors: DesignColors?
}

extension View {
    /// Text colour and accent of the design (`nil` leaves both to the system).
    @ViewBuilder func designText(_ colors: DesignColors?) -> some View {
        if let colors {
            self.foregroundStyle(Color(hex: colors.text)).tint(Color(hex: colors.accent))
        } else {
            self
        }
    }
}
