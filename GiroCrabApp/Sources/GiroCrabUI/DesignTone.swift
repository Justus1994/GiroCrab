import SwiftUI

/// Einstellungen › Darstellung: a base tone for the columns and text, combined with one accent
/// (docs/DARSTELLUNG_UI.md). Every combination offered is readable (≥ 4.5:1, `isReadable`).
enum DesignTone: String, CaseIterable, Identifiable {
    case automatic, light, warm, sage, dark
    static let key = "appearance.tone"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: String(localized: "Automatisch")
        case .light: String(localized: "Hell")
        case .warm: String(localized: "Warm")
        case .sage: String(localized: "Salbei")
        case .dark: String(localized: "Dunkel")
        }
    }

    /// Automatic follows the system's appearance when the colours are worked out.
    var resolved: DesignTone {
        guard self == .automatic else { return self }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" ? .dark : .light
    }

    /// sidebar, list, inspector, text
    var columns: (String, String, String, String) {
        switch resolved {
        case .automatic, .light: ("#F3F4F6", "#FFFFFF", "#FFFFFF", "#0F172A")
        case .warm: ("#F2EDE6", "#FFFFFF", "#F8F5F0", "#222222")
        case .sage: ("#EDF1EC", "#FBFCFA", "#F4F6F2", "#1F2A22")
        case .dark: ("#0B1220", "#1E1E1E", "#1E1E1E", "#F1F5F9")
        }
    }
}

enum DesignAccentChoice: String, CaseIterable, Identifiable {
    case blue, green, ochre, orange, purple, graphite
    static let key = "appearance.accent"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: String(localized: "Blau")
        case .green: String(localized: "Grün")
        case .ochre: String(localized: "Ocker")
        case .orange: String(localized: "Orange")
        case .purple: String(localized: "Lila")
        case .graphite: String(localized: "Graphit")
        }
    }

    /// Darker on light tones, lighter on the dark one, so it stays readable as text.
    func hex(dark: Bool) -> String {
        switch self {
        case .blue: dark ? "#60A5FA" : "#0066CC"
        case .green: dark ? "#4ADE80" : "#166534"
        case .ochre: dark ? "#E0B341" : "#8A5A00"
        case .orange: dark ? "#FB923C" : "#B13A0A"
        case .purple: dark ? "#C084FC" : "#7E22CE"
        case .graphite: dark ? "#CBD5E1" : "#4B5563"
        }
    }
}

extension DesignColors {
    static func compose(_ tone: DesignTone, _ accent: DesignAccentChoice) -> DesignColors {
        let dark = tone.resolved == .dark
        let c = tone.columns
        return DesignColors(dark: dark, sidebar: c.0, list: c.1, inspector: c.2, text: c.3, accent: accent.hex(dark: dark))
    }

    /// Text and accent readable on every column (WCAG AA, 4.5:1).
    var isReadable: Bool {
        backgrounds.allSatisfy { ReadableColor.contrast(text, $0.hex) >= 4.5 && ReadableColor.contrast(accent, $0.hex) >= 4.5 }
    }

    /// The composed design saved in the settings.
    static var composedFromDefaults: DesignColors {
        let d = UserDefaults.standard
        return compose(DesignTone(rawValue: d.string(forKey: DesignTone.key) ?? "") ?? .automatic,
                       DesignAccentChoice(rawValue: d.string(forKey: DesignAccentChoice.key) ?? "") ?? .blue)
    }
}

extension AppAppearance {
    /// Tone and accent this appearance stands for in the new picker (earlier designs: the closest pair);
    /// nil for the own design.
    var toneAndAccent: (DesignTone, DesignAccentChoice)? {
        switch self {
        case .system: (.automatic, .blue)
        case .light, .classic: (.light, .blue)
        case .dark: (.dark, .blue)
        case .yellow: (.light, .ochre)
        case .green: (.light, .green)
        case .orange: (.light, .orange)
        case .purple: (.light, .purple)
        case .yellowDark: (.dark, .ochre)
        case .greenDark: (.dark, .green)
        case .orangeDark: (.dark, .orange)
        case .purpleDark: (.dark, .purple)
        case .sage: (.sage, .green)
        case .ochre: (.warm, .ochre)
        case .composed: (DesignTone(rawValue: UserDefaults.standard.string(forKey: DesignTone.key) ?? "") ?? .automatic,
                         DesignAccentChoice(rawValue: UserDefaults.standard.string(forKey: DesignAccentChoice.key) ?? "") ?? .blue)
        case .custom: nil
        }
    }

    /// The appearance for a pair: the plain system appearances where they fit, else the composed design.
    static func of(_ tone: DesignTone, _ accent: DesignAccentChoice) -> AppAppearance {
        guard accent == .blue else { return .composed }
        switch tone {
        case .automatic: return .system
        case .light: return .light
        case .dark: return .dark
        case .warm, .sage: return .composed
        }
    }
}

/// Grundton and Akzentfarbe as rows of swatches, with a live preview.
struct ToneAccentPicker: View {
    @AppStorage(AppAppearance.defaultsKey) private var appearance: AppAppearance = .system
    @AppStorage(DesignTone.key) private var toneRaw = DesignTone.automatic.rawValue
    @AppStorage(DesignAccentChoice.key) private var accentRaw = DesignAccentChoice.blue.rawValue

    var body: some View {
        let current = appearance.toneAndAccent
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Grundton") {
                HStack(spacing: 8) {
                    ForEach(DesignTone.allCases) { tone in
                        swatchButton(selected: current?.0 == tone, title: tone.title) {
                            pick(tone, current?.1 ?? .blue)
                        } swatch: {
                            let c = DesignTone.columns(tone)
                            HStack(spacing: 0) { Color(hex: c.0); Color(hex: c.1) }
                        }
                    }
                }
            }
            LabeledContent("Akzentfarbe") {
                HStack(spacing: 8) {
                    ForEach(DesignAccentChoice.allCases) { accent in
                        let tone = current?.0 ?? .automatic
                        let readable = DesignColors.compose(tone, accent).isReadable
                        swatchButton(selected: current?.1 == accent && appearance != .custom, title: accent.title) {
                            pick(tone, accent)
                        } swatch: {
                            Circle().fill(Color(hex: accent.hex(dark: tone.resolved == .dark))).padding(5)
                        }
                        .disabled(!readable)
                        .help(readable ? accent.title : String(localized: "Mit diesem Grundton schwer lesbar"))
                    }
                    swatchButton(selected: appearance == .custom, title: String(localized: "Eigene …")) {
                        appearance = .custom
                    } swatch: {
                        Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center)).padding(5)
                    }
                }
            }
        }
    }

    private func pick(_ tone: DesignTone, _ accent: DesignAccentChoice) {
        toneRaw = tone.rawValue
        accentRaw = accent.rawValue
        appearance = AppAppearance.of(tone, accent)
    }

    private func swatchButton(selected: Bool, title: String, action: @escaping () -> Void,
                              @ViewBuilder swatch: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                swatch()
                    .frame(width: 34, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(selected ? Theme.accent : Theme.border, lineWidth: selected ? 2 : 1))
                Text(title).appFont(.caption2).foregroundStyle(selected ? Theme.accent : Theme.secondary).fixedSize()
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension DesignTone {
    /// The columns of a tone for its swatch (automatic shows light and dark).
    static func columns(_ tone: DesignTone) -> (String, String) {
        tone == .automatic ? ("#F3F4F6", "#1E1E1E") : (tone.columns.0, tone.columns.1)
    }
}
