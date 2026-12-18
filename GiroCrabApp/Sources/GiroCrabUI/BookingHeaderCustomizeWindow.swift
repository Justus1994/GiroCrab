#if os(macOS)
import SwiftUI

/// Ansicht › Kopfleiste anpassen …, see docs/SYMBOLLEISTE_UI.md.
struct BookingHeaderCustomizeWindow: View {
    static let id = "booking-header-customize"

    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.textScale) private var textScale
    @AppStorage(ViewLayout.lastFetchKey) private var showLastFetch = false
    @AppStorage(ViewLayout.headerBankNameKey) private var showBankName = true
    @AppStorage(ViewLayout.headerAccountIdentifierKey) private var showAccountIdentifier = true
    @AppStorage(ViewLayout.headerAccountHolderKey) private var showAccountHolder = true
    @AppStorage(ViewLayout.headerAccountNoteKey) private var showAccountNote = true
    @AppStorage(ViewLayout.headerCardAvailabilityKey) private var showCardAvailability = true
    @AppStorage(ViewLayout.headerCardAvailabilityPlacementKey) private var cardPlacement = CardAvailabilityPlacement.trailing
    @Bindable private var store = BookingHeaderLayoutStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            List {
                Section("Kontoinformationen") {
                    Toggle("Bankname", isOn: $showBankName)
                    Toggle("IBAN / Kontonummer", isOn: $showAccountIdentifier)
                    Toggle("Kontoinhaber", isOn: $showAccountHolder)
                        .help("Zeigt den in den Kontoeinstellungen hinterlegten Namen.")
                    Toggle("Abrufzeit", isOn: $showLastFetch)
                    Toggle("Kontonotiz", isOn: $showAccountNote)
                    Toggle("Verfügbarer Kartenbetrag", isOn: $showCardAvailability)
                    Picker("Position des Kartenbetrags", selection: $cardPlacement) {
                        ForEach(CardAvailabilityPlacement.allCases, id: \.self) { position in
                            Text(position.title).tag(position)
                        }
                    }
                    .disabled(!showCardAvailability)
                }
            }
            .appFont(.body)
            .listStyle(.inset)
            .toggleStyle(.checkbox)
            Divider()
            HStack {
                Button("Standard wiederherstellen", action: store.restoreDefaults)
                .disabled(!showLastFetch
                    && showBankName && showAccountIdentifier && showAccountHolder && showAccountNote
                    && showCardAvailability && cardPlacement == .trailing)
                Spacer()
                Button("Fertig") { dismissWindow(id: Self.id) }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 400 * textScale, height: 290 * textScale + 55)
        .onChange(of: model.isUnlocked, initial: true) {
            if !model.isUnlocked { dismissWindow(id: Self.id) }
        }
    }
}
#endif
