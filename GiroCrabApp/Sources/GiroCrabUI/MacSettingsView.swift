#if os(macOS)
import SwiftUI
import GiroCrabCore

/// The Mac's settings window: six areas in a bar on the left with a search above them; larger topics open as a page
/// of their area. Every setting has one place. Design page: `docs/DARSTELLUNG_UI.md`.
struct MacSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.textScale) private var textScale
    @State private var query = ""
    @State private var showKeySheet = false

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                PillSearchField(placeholder: "Suchen …", text: $query)
                    .onSubmit { if let first = hits.first { open(first.tab) } }
                if query.isEmpty {
                    ForEach(SettingsTab.areas, id: \.self) { area in
                        row(area.title, area.systemImage, chosen: model.settingsTab.area == area) { model.settingsTab = area }
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(hits) { hit in
                                Button { open(hit.tab) } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(hit.title).foregroundStyle(Theme.text).lineLimit(2)
                                        Text(hit.tab.path).appFont(.caption).foregroundStyle(Theme.secondary)
                                    }
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            if hits.isEmpty { Text("Nichts gefunden").foregroundStyle(Theme.secondary).padding(8) }
                        }
                    }
                }
                Spacer(minLength: 0)
                AppVersionFooter()
            }
            .appFont(.body)
            .padding(12)
            .frame(width: 200 * textScale)
            .background(Theme.systemSurface)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if model.settingsTab.isSubpage {
                        Button { model.settingsTab = model.settingsTab.area } label: {
                            Label(model.settingsTab.area.title, systemImage: "chevron.left").labelStyle(.iconOnly)
                                .frame(width: 22, height: 22).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(model.settingsTab.area.title)
                    }
                    Text(model.settingsTab.title).appFont(.title2, weight: .semibold)
                }
                .padding(.horizontal, 20).padding(.top, 14)
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 780 * textScale, height: height)
    }

    private var height: CGFloat { max(360, min(640, (NSScreen.main?.visibleFrame.height ?? 900) - 80)) }

    @ViewBuilder private var page: some View {
        switch model.settingsTab {
        case .general: MacGeneralSettings()
        case .appearance: MacAppearanceSettings()
        case .bookings: MacBookingSettings()
        case .merchants: MerchantRecognitionSettings().disabled(!model.isUnlocked)
        case .banks: BankConnectionsSettings().disabled(!model.isUnlocked)
        case .documents: DocumentFolderSettings().disabled(!model.isUnlocked)
        case .security:
            VStack(spacing: 0) {
                SecuritySettings(showKeySheet: $showKeySheet)
            }
        case .externalAccess: ExternalAccessSettings().disabled(!model.isUnlocked)
        case .updates: UpdateSettings()
        }
    }

    private func row(_ title: String, _ symbol: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 20)
                Text(title).fontWeight(chosen ? .semibold : .regular)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 8)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(chosen ? Theme.selection : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var hits: [SettingsHit] { SettingsHit.search(query) }
    private func open(_ tab: SettingsTab) { model.settingsTab = tab; query = "" }
}

extension SettingsTab {
    static let areas: [SettingsTab] = [.general, .appearance, .bookings, .banks, .documents, .security]

    /// The entry of the left bar a page belongs to.
    var area: SettingsTab {
        switch self {
        case .merchants: .bookings
        case .updates: .general
        case .externalAccess: .security
        default: self
        }
    }
    var isSubpage: Bool { area != self }

    var title: String {
        switch self {
        case .general: String(localized: "Allgemein")
        case .appearance: String(localized: "Aussehen")
        case .bookings: String(localized: "Buchungen")
        case .banks: String(localized: "Banken")
        case .documents: String(localized: "Dokumente")
        case .security: String(localized: "Sicherheit")
        case .merchants: String(localized: "Händler")
        case .updates: String(localized: "Updates")
        case .externalAccess: String(localized: "Externe Analyse")
        }
    }

    var path: String { isSubpage ? "\(area.title) › \(title)" : title }

    var systemImage: String {
        switch self {
        case .general, .updates: "gearshape"
        case .appearance: "paintbrush"
        case .bookings, .merchants: "list.bullet"
        case .banks: "building.columns"
        case .documents: "doc.on.doc"
        case .security, .externalAccess: "lock"
        }
    }
}

/// What the settings search finds: the setting's name, further words for it, and its page.
struct SettingsHit: Identifiable {
    let title: String
    var words = ""
    let tab: SettingsTab
    var id: String { title }

    static var all: [SettingsHit] {
        [
            .init(title: String(localized: "Sprache"), tab: .general),
            .init(title: String(localized: "Beim Start zeigen"), words: String(localized: "Übersicht Startseite"), tab: .general),
            .init(title: String(localized: "Dock und Menüleiste"), tab: .general),
            .init(title: String(localized: "Updates"), words: String(localized: "Aktualisierung Version"), tab: .updates),
            .init(title: String(localized: "Automatisch, Hell, Dunkel"), words: String(localized: "Design Farbe Nachtmodus"), tab: .appearance),
            .init(title: String(localized: "Akzentfarbe"), words: String(localized: "Design Farbe"), tab: .appearance),
            .init(title: String(localized: "Schriftgröße"), words: String(localized: "Text Größe"), tab: .appearance),
            .init(title: String(localized: "Abstände"), words: String(localized: "Dichte Zeilen kompakt"), tab: .appearance),
            .init(title: String(localized: "Ausgaben in Rot"), words: String(localized: "Negative Beträge Farbe"), tab: .appearance),
            .init(title: String(localized: "Logos aus dem Internet laden"), words: String(localized: "Firmenlogos Bilder"), tab: .appearance),
            .init(title: String(localized: "Farbige Symbole links"), words: String(localized: "Seitenleiste"), tab: .appearance),
            .init(title: String(localized: "Durchscheinende Flächen"), words: String(localized: "Transparenz"), tab: .appearance),
            .init(title: String(localized: "Als geprüft markieren"), words: String(localized: "gelesen"), tab: .bookings),
            .init(title: String(localized: "Suche in natürlicher Sprache"), tab: .bookings),
            .init(title: String(localized: "Erstattungen mit der Ursprungsbuchung verrechnen"), tab: .bookings),
            .init(title: String(localized: "Saldo in der Buchungsliste anzeigen"), words: String(localized: "Kontostand Tag"), tab: .bookings),
            .init(title: String(localized: "Händler"), words: String(localized: "Erkennung Logo"), tab: .merchants),
            .init(title: String(localized: "Zwischenablage beim Öffnen einer Überweisung prüfen"), tab: .bookings),
            .init(title: String(localized: "Bankzugänge"), words: String(localized: "FinTS Konto Verbindung PIN"), tab: .banks),
            .init(title: String(localized: "Dokumente"), words: String(localized: "Belege Ordner Kontoauszüge"), tab: .documents),
            .init(title: String(localized: "Tresor"), words: String(localized: "Schlüssel Passwort Touch ID Sperre iCloud Sicherung"), tab: .security),
            .init(title: String(localized: "Privatmodus"), words: String(localized: "Beträge verbergen ausblenden"), tab: .security),
            .init(title: String(localized: "Externe Analyse"), words: String(localized: "KI MCP Schnittstelle"), tab: .externalAccess),
        ]
    }

    /// Every word typed must be found; names that contain the text come before mere further words.
    static func search(_ query: String) -> [SettingsHit] {
        let parts = query.split(separator: " ").map(String.init)
        guard !parts.isEmpty else { return [] }
        let found = all.filter { hit in
            let text = "\(hit.title) \(hit.words) \(hit.tab.path)"
            return parts.allSatisfy { text.localizedStandardContains($0) }
        }
        return found.filter { $0.title.localizedStandardContains(query) } + found.filter { !$0.title.localizedStandardContains(query) }
    }
}

/// A line that opens a page of the same area.
struct SettingsPageLink: View {
    @Environment(AppModel.self) private var model
    let title: LocalizedStringKey
    let tab: SettingsTab

    var body: some View {
        Button { model.settingsTab = tab } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct MacGeneralSettings: View {
    @AppStorage(HomeLayoutStore.atLaunchKey) private var homeAtLaunch = true

    var body: some View {
        Form {
            Section {
                Picker("Beim Start zeigen", selection: $homeAtLaunch) {
                    Text("Übersicht").tag(true)
                    Text("Zuletzt gewähltes Konto").tag(false)
                }
            }
            LanguageSettingsSection()
            DockAndMenuBarSettingsSection()
            Section { SettingsPageLink(title: "Updates …", tab: .updates) }
        }
        .formStyle(.grouped)
    }
}

private struct MacAppearanceSettings: View {
    @AppStorage(NegativeAmountStyle.defaultsKey) private var negativeAmountStyle: NegativeAmountStyle = .neutral
    @AppStorage(AppTextSize.defaultsKey) private var textSize: AppTextSize = .standard
    @AppStorage(ViewLayout.reduceTransparencyKey) private var reduceTransparency = false
    @AppStorage(BookingDensity.defaultsKey) private var bookingDensity: BookingDensity = .standard
    @AppStorage(SidebarDensity.defaultsKey) private var sidebarDensity: SidebarDensity = .defaultValue
    @AppStorage(SidebarSymbols.coloredKey) private var coloredSidebarSymbols = false

    var body: some View {
        Form {
            DesignSettingsSections()
            Section {
                Picker("Schriftgröße", selection: $textSize) {
                    ForEach(AppTextSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Tastenkürzel: ⌘+, ⌘− und ⌘0")
                Picker("Abstände", selection: Binding(get: { bookingDensity }, set: { d in
                    bookingDensity = d
                    sidebarDensity = d == .spacious ? .spacious : .compact
                })) {
                    Text("Eng").tag(BookingDensity.compact)
                    Text("Normal").tag(BookingDensity.standard)
                    Text("Weit").tag(BookingDensity.spacious)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Picker("Ausgaben", selection: $negativeAmountStyle) {
                    Text("Wie der Text").tag(NegativeAmountStyle.neutral)
                    Text("In Rot").tag(NegativeAmountStyle.red)
                    Text("Ohne Rot und Grün").tag(NegativeAmountStyle.contrast)
                }
                .help("„Ohne Rot und Grün“ zeigt Ausgaben orange und Einnahmen blau.")
                Toggle("Farbige Symbole links", isOn: $coloredSidebarSymbols)
                Toggle("Durchscheinende Flächen", isOn: Binding(get: { !reduceTransparency }, set: { reduceTransparency = !$0 }))
            }
            LogoSettingsSection()
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }
}

private struct MacBookingSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(NaturalSearch.defaultsKey) private var naturalSearch = false
    @AppStorage(ViewLayout.runningBalanceKey) private var showRunningBalance = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                SettingsInfoRow("Als geprüft markieren", help: Text(model.autoReviewDelay.helpText)) {
                    Picker("Als geprüft markieren", selection: $model.autoReviewDelay) {
                        ForEach(AutoReviewDelay.allCases) { Text($0.title).tag($0) }
                    }
                }
                if NaturalSearch.isAvailable {
                    SettingsInfoRow("Suche in natürlicher Sprache", help: Text("Suche zum Beispiel nach „Lebensmittel letzten Monat über 50 €“. Die Suche läuft auf diesem Gerät und nutzt Suchtext, Datum und Kategorienamen.")) {
                        Toggle("Suche in natürlicher Sprache", isOn: $naturalSearch)
                    }
                }
                SettingsInfoRow("Erstattungen mit der Ursprungsbuchung verrechnen", help: Text("Verknüpfte Erstattungen senken die Ausgabe im Monat der ursprünglichen Buchung, wenn beide Konten in der Auswertung enthalten sind. Kontostände bleiben gleich.")) {
                    Toggle("Erstattungen mit der Ursprungsbuchung verrechnen", isOn: Binding(
                        get: { model.netRefundsInStats },
                        set: { on in Task { await model.setNetRefundsInStats(on) } }
                    ))
                    .disabled(!model.isUnlocked)
                }
                SettingsInfoRow("Saldo in der Buchungsliste anzeigen", help: Text("Zeigt den Saldo nach jeder Buchung und zum Tagesende. Bei mehreren Konten werden Euro-Konten ohne Depots und Darlehen summiert. Die Reihenfolge am selben Tag kann vom Kontoauszug abweichen.")) {
                    Toggle("Saldo in der Buchungsliste anzeigen", isOn: $showRunningBalance)
                }
            }
            Section { SettingsPageLink(title: "Händler …", tab: .merchants) }
            TransferSettingsSection()
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }
}

/// Einstellungen › Sicherheit: how much the private mode covers, and the page for external analysis.
struct MacPrivacySections: View {
    @AppStorage(PrivacyMode.enabledKey) private var privacyMode = false
    @AppStorage(PrivacyMode.scopeKey) private var privacyScope = PrivacyMode.defaultScope

    var body: some View {
        Section {
            Toggle("Privatmodus", isOn: $privacyMode)
            SettingsInfoRow("Im Privatmodus ausblenden", help: Text("Wähle, ob nur Beträge oder auch Namen, Kontonummern und Verwendungszwecke verdeckt werden.")) {
                Picker("Im Privatmodus ausblenden", selection: $privacyScope) {
                    ForEach(PrivacyMode.Scope.allCases) { Text($0.title).tag($0) }
                }
            }
        } header: { Text("Privatmodus").appSectionHeader() }
        Section { SettingsPageLink(title: "Externe Analyse …", tab: .externalAccess) }
    }
}
#endif
