import SwiftUI

/// Einstellungen › Darstellung: System/Hell/Dunkel, four accent designs in light and dark, and an own design
/// with RGB sliders for the three main columns, the text and the accent.
struct AppearanceSettings: View {
    @AppStorage(AppAppearance.defaultsKey) private var appearance: AppAppearance = .system
    @AppStorage(DesignColors.customKey) private var customJSON = ""

    private var custom: Binding<DesignColors> {
        Binding(get: { DesignColors.custom(from: customJSON) }, set: { customJSON = $0.json })
    }

    var body: some View {
        Form {
            Section {
                ToneAccentPicker()
                Text("Der Grundton färbt Seitenleiste, Liste und Inspektor, die Akzentfarbe Auswahl, Knöpfe und Diagramme. Automatisch folgt Hell oder Dunkel des Systems. Schwer lesbare Kombinationen sind ausgegraut; „Eigene …“ öffnet das eigene Design mit Reglern.")
                    .appFont(.caption).foregroundStyle(.secondary)
                if let colors = appearance.colors(customJSON: customJSON) {
                    DesignPreview(colors: colors)
                }
            } header: { Text("Design").appSectionHeader() }
            Section {
                Picker("Bisherige Designs", selection: $appearance) {
                    ForEach(AppAppearance.groups, id: \.self) { group in
                        Section {
                            ForEach(group) { Text($0.title).tag($0) }
                        }
                    }
                }
            } header: { Text("Weitere").appSectionHeader() }
            if (appearance.effective ?? appearance) == .custom {
                Section {
                    Picker("Grundlage", selection: custom.dark) {
                        Text("Hell").tag(false)
                        Text("Dunkel").tag(true)
                    }
                    .pickerStyle(.segmented)
                    DesignColorRow(title: "Seitenleiste (links)", hex: custom.sidebar)
                    DesignColorRow(title: "Buchungsliste (Mitte)", hex: custom.list)
                    DesignColorRow(title: "Inspektor (rechts)", hex: custom.inspector)
                    DesignColorRow(title: "Schrift", hex: custom.text)
                    DesignColorRow(title: "Akzent", hex: custom.accent)
                    let unreadable = custom.wrappedValue.unreadableBackgrounds
                    if !unreadable.isEmpty {
                        Label("Schrift schwer lesbar auf: \(unreadable.joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                            .appFont(.caption).foregroundStyle(Theme.warning)
                    }
                    HStack {
                        Text("Übernehmen von").appFont(.caption).foregroundStyle(.secondary)
                        Button("Hell") { custom.wrappedValue = .light }
                        Button("Dunkel") { custom.wrappedValue = .dark }
                        Spacer()
                    }
                } header: { Text("Eigenes Design").appSectionHeader() }
            }
        }
        .formStyle(.grouped)
    }
}

/// The three columns of a design side by side, with text and accent, as a small preview.
private struct DesignPreview: View {
    let colors: DesignColors

    var body: some View {
        HStack(spacing: 2) {
            column(colors.sidebar, width: 70)
            column(colors.list, width: nil)
            column(colors.inspector, width: 80)
        }
        .frame(height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func column(_ hex: String, width: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Aa").appFont(.headline).foregroundStyle(Color(hex: colors.text))
            Capsule().fill(Color(hex: colors.accent)).frame(width: 24, height: 5)
            Capsule().fill(Color(hex: colors.text).opacity(0.35)).frame(width: 36, height: 4)
        }
        .padding(8)
        .frame(maxWidth: width ?? .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(width: width)
        .background(Color(hex: hex))
    }
}

/// One colour of the own design: system colour well and, opened, red/green/blue sliders (0–255).
private struct DesignColorRow: View {
    let title: LocalizedStringKey
    @Binding var hex: String
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            channel("Rot", 0)
            channel("Grün", 1)
            channel("Blau", 2)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(hex).appFont(.caption, design: .monospaced).foregroundStyle(.secondary)
                ColorPicker(title, selection: Binding(
                    get: { Color(hex: hex) },
                    set: { hex = $0.hexRGB ?? hex }
                ), supportsOpacity: false)
                .labelsHidden()
            }
        }
    }

    private func channel(_ name: LocalizedStringKey, _ index: Int) -> some View {
        let value = Binding<Double>(
            get: { Self.components(hex)[index] * 255 },
            set: { new in
                var c = Self.components(hex)
                c[index] = new.rounded() / 255
                hex = ReadableColor.hexString(c[0], c[1], c[2])
            }
        )
        return HStack {
            Text(name).frame(width: 44, alignment: .leading)
            Slider(value: value, in: 0...255) { Text(name) }
                .labelsHidden()
            Text("\(Int(value.wrappedValue))").appFont(.caption, monospacedDigit: true).frame(width: 32, alignment: .trailing)
        }
    }

    static func components(_ hex: String) -> [Double] {
        let (r, g, b) = ReadableColor.rgb(hex)
        return [r, g, b]
    }
}
