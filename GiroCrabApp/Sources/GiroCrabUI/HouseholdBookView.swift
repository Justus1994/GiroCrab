import SwiftUI
import GiroCrabCore

/// „Haushaltsbuch“ with its persons, „Diagramme“ and „Händler“ (docs/AUSWERTUNG_UI.md): one year, month by month.
struct HouseholdBookView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(BookAccounts.key) private var accountsRaw = BookAccounts.standard
    @AppStorage(ChartKind.layoutKey) private var chartsRaw = ""
    @AppStorage(PrivacyMode.enabledKey) private var privacyMode = false
    let data: MonthData?
    let tab: AnalysisTab
    @Binding var year: Int
    let open: (AnalysisTab) -> Void
    /// Something kept in the vault changed: load again.
    let changed: () -> Void
    @State private var customizing = false
    @State private var merchant: String?

    private var kinds: Set<BookAccounts> { BookAccounts.decode(accountsRaw) }
    private var person: MonthMatrix.Person? {
        guard case .person(let key) = tab else { return nil }
        return data?.persons.first { $0.key == key }
    }
    private var showsMerchants: Bool { tab.title == AnalysisTab.merchants.title }
    private var merchantKey: String? {
        if case .pinned(let i) = tab { return data.flatMap { $0.pinnedMerchants.indices.contains(i) ? $0.pinnedMerchants[i] : nil } }
        return merchant
    }

    var body: some View {
        if showsMerchants, let data {
            VStack(alignment: .leading, spacing: 14) {
                header
                MerchantsView(merchants: data.merchants, data: data, picked: merchantKey, pick: { merchant = $0; if tab != .merchants { open(.merchants) } }, pin: pin)
            }
            .padding([.horizontal, .top], 24)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if let data { page(data.counting(kinds)) } else { ProgressView().frame(maxWidth: .infinity, minHeight: 200) }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func page(_ counted: MonthData) -> some View {
        let palette = BookPalette(data ?? counted)
        if tab == .charts {
            let figures = BookFigures(counted, palette: palette)
            if counted.entries.isEmpty { empty } else {
                TileBoard(raw: $chartsRaw, standard: ChartKind.standard) { tile in
                    ChartTile(kind: tile.kind, rows: tile.size.rows, figures: figures, changed: changed)
                }
            }
        } else {
            let matrix = counted.matrix(person: person?.key)
            MonthMatrixView(data: counted, matrix: matrix, person: person?.key, palette: palette,
                            checks: counted.accountChecks(kinds, person: person?.key), changed: changed)
        }
    }

    private var empty: some View {
        Text("Keine Buchungen in diesem Zeitraum.").appFont(.callout).foregroundStyle(Theme.secondary).padding(.vertical, 16)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    Text(tab.title)
                    if let person { Text(verbatim: " · " + person.name).sensitive(.personal) }
                }
                .appFont(.title2, weight: .bold)
                Text(showsMerchants ? "Alles, was du bei einem Händler ausgegeben hast, Monat für Monat."
                     : tab == .charts ? "Kästen am Griff ziehen, an der Ecke größer oder kleiner machen."
                     : "Was kam rein, was ging raus, was bleibt übrig? Ein Klick auf einen Betrag zeigt die Buchungen.")
                    .appFont(.callout).foregroundStyle(Theme.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { yearPicker; chips; Spacer(minLength: 16); buttons }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) { yearPicker; Spacer(minLength: 16); buttons }
                    HStack(spacing: 8) { chips }
                }
                VStack(alignment: .leading, spacing: 10) {
                    yearPicker
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { chips } }
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { buttons } }
                }
            }
            if !showsMerchants, let data, data.ignores(kinds) {
                Text("Links sind nur andere Konten angekreuzt, deshalb zählen gerade diese.")
                    .appFont(.caption).foregroundStyle(Theme.secondary)
            }
        }
    }

    private var yearPicker: some View {
        HStack(spacing: 10) {
            Button("Vorheriges Jahr", systemImage: "chevron.left") { year -= 1 }
            Text(verbatim: String(year)).appFont(.body, weight: .semibold, monospacedDigit: true)
            Button("Nächstes Jahr", systemImage: "chevron.right") { year += 1 }
                .disabled(year >= Calendar.current.component(.year, from: Date()))
        }
        .labelStyle(.iconOnly).buttonStyle(.plain).padding(.trailing, 14)
    }

    @ViewBuilder private var chips: some View {
        if !showsMerchants {
            Text("Zählt mit:").appFont(.callout).foregroundStyle(Theme.secondary).fixedSize()
            ForEach(BookAccounts.allCases) { kind in
                let on = kinds.contains(kind)
                Button {
                    var now = kinds
                    if now.remove(kind) == nil { now.insert(kind) }
                    if !now.isEmpty { accountsRaw = BookAccounts.encode(now) }
                } label: {
                    HStack(spacing: 4) {
                        if on { Image(systemName: "checkmark").appFont(.caption2, weight: .semibold) }
                        Text(kind.title).fixedSize()
                    }
                    .appFont(.callout).foregroundStyle(on ? Theme.text : Theme.secondary)
                    .padding(.horizontal, 11).padding(.vertical, 4)
                    .background(Capsule().fill(on ? Theme.accent.opacity(0.14) : .clear))
                    .overlay(Capsule().inset(by: 0.5).stroke(on ? Theme.accent : Theme.border, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        let blocked = privacyMode || data?.entries.isEmpty != false
        if tab == .charts {
            Button("Anpassen") { customizing = true }.fixedSize()
                .capturablePopover(isPresented: $customizing, arrowEdge: .bottom) {
                    BoardCustomizer(raw: $chartsRaw, standard: ChartKind.standard, title: "Was möchtest du sehen?", done: { customizing = false }) { EmptyView() }
                }
        }
        Button("Als PDF sichern …") { savePDF() }.fixedSize().disabled(blocked || (showsMerchants && merchantSum == nil))
        Button("Nach Excel …") { if let data { model.saveMonthWorkbook(data.counting(kinds), palette: BookPalette(data)) } }
            .fixedSize().disabled(blocked)
            .help("Das ganze Haushaltsbuch als Excel-Datei mit Formeln, Diagrammen und allen Buchungen")
    }

    // MARK: - Actions

    private var merchantSum: MerchantSum? {
        let all = data?.merchants ?? []
        return all.first { $0.key == merchantKey } ?? all.first
    }

    private func pin(_ key: String) {
        guard let data else { return }
        let now = data.pinnedMerchants.contains(key) ? data.pinnedMerchants.filter { $0 != key } : data.pinnedMerchants + [key]
        if tab != .merchants { merchant = key; open(.merchants) }
        Task { await model.setPinnedMerchants(now); changed() }
    }

    private func savePDF() {
        guard model.isUnlocked, !privacyMode, let data else { return }
        let counted = data.counting(kinds), palette = BookPalette(data)
        let name: String, pdf: Data?
        if showsMerchants {
            guard let m = merchantSum else { return }
            name = m.name + " " + String(data.year)
            pdf = PDFPage.data(of: MerchantPrintPage(merchant: m, data: data).environment(\.colorScheme, .light), size: MerchantPrintPage.size)
        } else if tab == .charts {
            name = String(localized: "Diagramme") + " " + String(data.year)
            let tiles = BoardStore.decode(chartsRaw, standard: ChartKind.standard).filter { !$0.isHidden }
            pdf = PDFPage.data(of: ChartsPrintPage(tiles: tiles, figures: BookFigures(counted, palette: palette)).environment(\.colorScheme, .light),
                               size: ChartsPrintPage.size)
        } else {
            name = String(localized: "Haushaltsbuch \(String(data.year))")
            let matrix = counted.matrix(person: person?.key)
            pdf = PDFPage.data(of: MonthPrintPage(matrix: matrix, rows: MonthMatrixView.visible(matrix), person: person?.name, palette: palette)
                .environment(\.colorScheme, .light), size: MonthPrintPage.size)
        }
        guard let pdf else { return }
        let safe = name.map { "/:\\".contains($0) ? "-" : String($0) }.joined()
        model.presentExportFile(data: pdf, format: .pdf, filename: safe + ".pdf")
    }
}
