import SwiftUI

/// Einstellungen › Aussehen, top card: Automatisch/Hell/Dunkel as small windows and the accent.
struct DesignSettingsSections: View {
    @AppStorage(AppAppearance.defaultsKey) private var appearance: AppAppearance = .system
    @AppStorage(DesignAccent.key) private var accent: DesignAccent = .standard
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Section {
            HStack(spacing: 18) {
                ForEach(AppAppearance.allCases) { a in
                    choice(a.title, selected: appearance == a) { appearance = a } swatch: {
                        preview(a)
                            .frame(width: 104, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border))
                            .padding(3)
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(appearance == a ? Theme.accent : .clear, lineWidth: 2))
                    }
                }
            }
            .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 10) {
                Text("Akzentfarbe")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 4)], spacing: 10) {
                    ForEach(DesignAccent.allCases) { a in
                        choice(a.title, selected: accent == a) { accent = a } swatch: {
                            Circle().fill(Color(hex: scheme == .dark ? a.fill.dark : a.fill.light))
                                .frame(width: 26, height: 26)
                                .padding(4)
                                .overlay(Circle().strokeBorder(accent == a ? Theme.text : .clear, lineWidth: 2))
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func preview(_ a: AppAppearance) -> some View {
        HStack(spacing: 0) {
            if a != .dark { Color(hex: "#F3F3F4").frame(maxWidth: 20); Color(hex: "#FFFFFF") }
            if a != .light { Color(hex: "#18191B").frame(maxWidth: 20); Color(hex: "#1F2022") }
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void,
                        @ViewBuilder swatch: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                swatch()
                Text(title).appFont(.caption, weight: selected ? .semibold : .regular)
                    .foregroundStyle(selected ? Theme.text : Theme.secondary).fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
