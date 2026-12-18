import SwiftUI
import GiroCrabCore

/// "Finanzübersicht für die Bank" (docs/FINANZUEBERSICHT_UI.md): a self-made overview for a loan or a
/// flat application – monthly averages per year over up to three years, wealth and debts – as a PDF.
/// It is clearly marked as an own compilation, never as a bank document.
enum FinanceReport {
    struct Year: Identifiable, Equatable {
        /// "Dez. 2025 – Nov. 2026"
        let label: String
        /// Monthly averages (cents, positive).
        let income: Int64
        let consumption: Int64
        let invested: Int64
        var free: Int64 { income - consumption - invested }
        var id: String { label }
    }

    struct Wealth: Equatable {
        var liquid: Int64 = 0
        var depots: Int64 = 0
        var tangible: Int64 = 0
        var loans: Int64 = 0
        var total: Int64 { liquid + depots + tangible + loans }
    }

    /// The twelve-month windows ending today, newest last: (from, to) as ISO days.
    static func windows(years: Int, today: Date, calendar: Calendar = .current) -> [(from: String, to: String, label: String)] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.setLocalizedDateFormatFromTemplate("MMMyyyy")
        return (0..<years).reversed().map { back in
            let to = calendar.date(byAdding: .month, value: -12 * back, to: today)!
            let from = calendar.date(byAdding: DateComponents(month: -12, day: 1), to: to)!
            return (AnalysisRange.iso(from, calendar), AnalysisRange.iso(to, calendar), "\(f.string(from: from)) – \(f.string(from: to))")
        }
    }

    static func year(label: String, flow: SelectionFlow) -> Year {
        Year(label: label, income: max(0, flow.incomeCents) / 12, consumption: abs(flow.consumptionCents) / 12,
             invested: abs(flow.investedCents) / 12)
    }

    /// Balances by kind (EUR only, like every sum, #569); `tangible` tells Sachwerte from depots.
    /// A joint account counts with the own share only (`share`: account → percent, default 100).
    static func wealth(_ accounts: [Account], tangible: (Int64) -> Bool, share: [Int64: Int] = [:]) -> Wealth {
        var w = Wealth()
        for a in accounts where a.currency == "EUR" {
            let cents = part(a.balanceCents, share[a.id] ?? 100)
            switch a.kind {
            case .loan: w.loans += cents
            case .brokerage: if tangible(a.id) { w.tangible += cents } else { w.depots += cents }
            default: w.liquid += cents
            }
        }
        return w
    }

    // MARK: - Joint accounts (#2291): the own share of an account, e.g. 50 % of a joint rental account

    /// The shares offered for an account, in percent.
    static let shareChoices = [100, 75, 50, 33, 25]

    /// "12:50,15:33" → [12: 50, 15: 33]; only shares between 1 and 99 are kept (100 is the default).
    static func shares(_ raw: String) -> [Int64: Int] {
        var out: [Int64: Int] = [:]
        for item in raw.split(separator: ",") {
            let pair = item.split(separator: ":")
            guard pair.count == 2, let id = Int64(pair[0]), let p = Int(pair[1]), (1...99).contains(p) else { continue }
            out[id] = p
        }
        return out
    }

    static func encodeShares(_ shares: [Int64: Int]) -> String {
        shares.filter { (1...99).contains($0.value) }.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ",")
    }

    /// The own part of an amount, rounded to the cent.
    static func part(_ cents: Int64, _ percent: Int) -> Int64 {
        percent >= 100 ? cents : (cents * Int64(percent) + (cents >= 0 ? 50 : -50)) / 100
    }

    /// The accounts grouped by their share, so each group's figures can be scaled once.
    static func groups(_ ids: [Int64], share: [Int64: Int]) -> [(percent: Int, ids: [Int64])] {
        Dictionary(grouping: ids) { share[$0] ?? 100 }.map { (percent: $0.key, ids: $0.value) }.sorted { $0.percent > $1.percent }
    }

    static func scaled(_ flow: SelectionFlow, _ percent: Int) -> SelectionFlow {
        var f = flow
        f.incomeCents = part(flow.incomeCents, percent)
        f.consumptionCents = part(flow.consumptionCents, percent)
        f.investedCents = part(flow.investedCents, percent)
        return f
    }

    static func adding(_ a: SelectionFlow, _ b: SelectionFlow) -> SelectionFlow {
        var f = a
        f.incomeCents += b.incomeCents
        f.consumptionCents += b.consumptionCents
        f.investedCents += b.investedCents
        return f
    }

    /// Category sums of several share groups as one list: scaled per group, added up per category.
    static func merged(_ lists: [(percent: Int, categories: [GiroCrabCore.Category])]) -> [GiroCrabCore.Category] {
        var order: [Int64] = []
        var byID: [Int64: GiroCrabCore.Category] = [:]
        for (percent, list) in lists {
            for c in list {
                var scaled = c
                scaled.totalCents = part(c.totalCents, percent)
                scaled.ownTotalCents = part(c.ownTotalCents, percent)
                if var known = byID[c.id] {
                    known.totalCents += scaled.totalCents
                    known.ownTotalCents += scaled.ownTotalCents
                    byID[c.id] = known
                } else {
                    order.append(c.id)
                    byID[c.id] = scaled
                }
            }
        }
        return order.compactMap { byID[$0] }
    }
}

/// Options and preview of the bank overview; "Als PDF sichern …" writes the page.
struct FinanceReportSheet: View {
    /// Shown as a page of the window (top tab) instead of a dialog: no cancel / close button.
    var embedded = false

    init(embedded: Bool = false) { self.embedded = embedded }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var compact: Bool { sizeClass == .compact }
    #else
    private var compact: Bool { false }
    #endif
    @State private var years = 3
    @State private var showWealth = true
    @State private var note = ""
    @State private var rows: [FinanceReport.Year] = []
    @State private var statement: HouseholdStatement.Statement?

    /// Accounts left out of the overview (unchecked), remembered; everything else counts.
    @AppStorage("bank.excludedAccounts") private var excludedRaw = ""
    private var excluded: Set<Int64> { Set(excludedRaw.split(separator: ",").compactMap { Int64($0) }) }

    private var accounts: [Account] { model.allAccounts.filter { !excluded.contains($0.id) } }

    /// The own share of joint accounts in percent (#2291), remembered; not listed = 100 %.
    @AppStorage("bank.accountShares") private var sharesRaw = ""
    private var shares: [Int64: Int] { FinanceReport.shares(sharesRaw) }

    private func setShare(_ id: Int64, _ percent: Int) {
        var all = shares
        all[id] = percent
        sharesRaw = FinanceReport.encodeShares(all)
    }

    /// Included accounts that count with a share below 100 %.
    private var jointCount: Int { accounts.filter { (shares[$0.id] ?? 100) < 100 }.count }

    private func setIncluded(_ ids: [Int64], _ on: Bool) {
        var set = excluded
        if on { set.subtract(ids) } else { set.formUnion(ids) }
        excludedRaw = set.sorted().map(String.init).joined(separator: ",")
    }

    private var owners: String {
        let names = Set(accounts.map { $0.owner.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        return names.sorted().joined(separator: ", ")
    }

    private var page: FinanceReportPage {
        FinanceReportPage(owners: owners, statement: statement, rows: rows,
                          wealth: showWealth ? FinanceReport.wealth(accounts, tangible: model.isTangible, share: shares) : nil,
                          note: note, jointCount: jointCount)
    }

    var body: some View {
        sideBySide(compact, spacing: 0).callAsFunction {
            Form {
                Section {
                    Picker("Zeitraum", selection: $years) {
                        Text("12 Monate").tag(1)
                        Text("2 Jahre").tag(2)
                        Text("3 Jahre").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text("Je 12 Monate und als Durchschnitt pro Monat.").appFont(.caption).foregroundStyle(Theme.secondary)
                } header: { Text("Zeitraum").appSectionHeader() }
                Section {
                    // a checkbox per account, a group's box takes all of its accounts at once
                    ForEach(model.accountMenuSections, id: \.id) { section in
                        let ids = section.accounts.map(\.id)
                        Toggle(isOn: Binding(get: { ids.allSatisfy { !excluded.contains($0) } }, set: { setIncluded(ids, $0) })) {
                            Text(section.title).appFont(.callout, weight: .semibold).sensitive(.labels)
                        }
                        ForEach(section.accounts, id: \.id) { a in
                            HStack {
                                Toggle(isOn: Binding(get: { !excluded.contains(a.id) }, set: { setIncluded([a.id], $0) })) {
                                    Text(a.name).appFont(.callout).sensitive()
                                }
                                Spacer(minLength: 4)
                                if !excluded.contains(a.id) {
                                    // joint account: only the own share counts
                                    Picker("Anteil", selection: Binding(get: { shares[a.id] ?? 100 }, set: { setShare(a.id, $0) })) {
                                        ForEach(FinanceReport.shareChoices, id: \.self) { Text(verbatim: "\($0) %").tag($0) }
                                    }
                                    .labelsHidden()
                                    .fixedSize()
                                    .help("Gemeinschaftskonto: nur dein Anteil zählt (z. B. 50 %)")
                                }
                            }
                            .padding(.leading, 18)
                        }
                    }
                    Text("\(accounts.count) von \(model.allAccounts.count) Konten einbezogen").appFont(.caption).foregroundStyle(Theme.secondary)
                    Text("Gemeinschaftskonto? Rechts den eigenen Anteil wählen – Einnahmen, Ausgaben und Saldo zählen dann nur anteilig.")
                        .appFont(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                    Toggle("Vermögen und Schulden zeigen", isOn: $showWealth)
                } header: { Text("Konten und Inhalt").appSectionHeader() }
                Section {
                    TextField("z. B. Einmalzahlung März 2025 (Erbschaft)", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                } header: { Text("Hinweise für die Bank").appSectionHeader() }
                Section {
                    Text("Eine eigene Aufstellung aus deinen Kontodaten, kein Bankdokument. Banken verlangen meist zusätzlich Gehaltsnachweise, Kontoauszüge und eine SCHUFA-Auskunft.")
                        .appFont(.caption).foregroundStyle(Theme.warning)
                }
            }
            .formStyle(.grouped)
            .macCheckbox()
            .frame(width: compact ? nil : 340)
            .frame(maxHeight: compact ? 360 : nil)
            VStack(spacing: 10) {
                ScrollView {
                    page.scaleEffect(0.72, anchor: .topLeading)
                        .frame(width: FinanceReportPage.size.width * 0.72, height: FinanceReportPage.size.height * 0.72,
                               alignment: .topLeading)
                        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                        .sensitive([.personal, .amounts])
                        .padding(16)
                }
                HStack {
                    if !embedded { Button("Abbrechen") { dismiss() } }
                    Spacer()
                    Button("Als PDF sichern …") { save() }.buttonStyle(.borderedProminent).disabled(rows.isEmpty)
                }
                .padding([.horizontal, .bottom], 16)
            }
            .frame(minWidth: embedded ? 0 : 470)
            .background(Theme.systemSurface)
        }
        .frame(minWidth: embedded ? 0 : 820, minHeight: embedded ? 0 : 640)
        .task(id: "\(years)#\(excludedRaw)#\(sharesRaw)#\(model.allAccounts.count)") { await load() }
    }

    private func load() async {
        let groups = FinanceReport.groups(accounts.map(\.id), share: shares)
        let windows = FinanceReport.windows(years: years, today: Date())
        let result = try? await model.vaultOffMain { vault -> ([FinanceReport.Year], HouseholdStatement.Statement?) in
            // each share group once, scaled to the own share, then added up (joint accounts, #2291)
            func flow(_ from: String, _ to: String) throws -> SelectionFlow? {
                var total: SelectionFlow?
                for g in groups {
                    let f = FinanceReport.scaled(try vault.selectionFlowForTotals(accountIds: g.ids, dateFrom: from, dateTo: to), g.percent)
                    total = total.map { FinanceReport.adding($0, f) } ?? f
                }
                return total
            }
            let years = try windows.compactMap { w in try flow(w.from, w.to).map { FinanceReport.year(label: w.label, flow: $0) } }
            // the household calculation of the last twelve months, as a monthly average
            guard let last = windows.last else { return (years, nil) }
            func categories(_ d: BookingDirection) throws -> [GiroCrabCore.Category] {
                FinanceReport.merged(try groups.map { g in
                    (g.percent, try vault.listCategoriesFilteredAmount(dateFrom: last.from, dateTo: last.to, accountIds: g.ids, checked: nil, direction: d,
                                                                       amountMinCents: nil, amountMaxCents: nil, tagIds: [], untaggedOnly: false))
                })
            }
            return (years, HouseholdStatement.make(income: try categories(.income), expenses: try categories(.expense), months: 12))
        }
        // windows before the first booking say nothing: left out, also from the average
        if let result = result ?? nil {
            rows = result.0.filter { $0.income != 0 || $0.consumption != 0 || $0.invested != 0 }
            statement = result.1
        }
    }

    private func save() {
        guard let data = PDFPage.data(of: page.environment(\.colorScheme, .light), size: FinanceReportPage.size) else { return }
        model.presentExportFile(data: data, format: .pdf, filename: String(localized: "Finanzübersicht") + ".pdf")
    }
}

/// The A4 page: plain, serious, marked as an own compilation on top and at the bottom.
struct FinanceReportPage: View {
    let owners: String
    let statement: HouseholdStatement.Statement?
    let rows: [FinanceReport.Year]
    let wealth: FinanceReport.Wealth?
    let note: String
    /// Joint accounts counted with the own share only.
    var jointCount = 0

    static let size = CGSize(width: 595, height: 842)

    private var average: FinanceReport.Year? {
        guard !rows.isEmpty else { return nil }
        let n = Int64(rows.count)
        return FinanceReport.Year(label: String(localized: "Durchschnitt"),
                                  income: rows.map(\.income).reduce(0, +) / n,
                                  consumption: rows.map(\.consumption).reduce(0, +) / n,
                                  invested: rows.map(\.invested).reduce(0, +) / n)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finanzübersicht · Selbstauskunft").font(.system(size: 20, weight: .bold))
            Text(verbatim: [owners, String(localized: "erstellt am \(Date().formatted(date: .long, time: .omitted))")]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 10)).foregroundStyle(.secondary)
            if let statement {
                Text("Haushaltsrechnung (Durchschnitt je Monat, letzte 12 Monate)").font(.system(size: 11, weight: .bold)).padding(.top, 6)
                HStack(alignment: .top, spacing: 18) {
                    statementColumn(String(localized: "Einnahmen"), statement.income, statement.incomeTotal)
                    statementColumn(String(localized: "Ausgaben"), statement.expenses, statement.expenseTotal)
                }
                line(String(localized: "Freies Einkommen pro Monat"), statement.surplus, bold: true)
            }
            Text("Entwicklung (Durchschnitt je Monat)").font(.system(size: 11, weight: .bold)).padding(.top, 6)
            table
            if let wealth {
                Text("Vermögen und Verbindlichkeiten (heute)").font(.system(size: 11, weight: .bold)).padding(.top, 6)
                VStack(spacing: 0) {
                    line(String(localized: "Guthaben (Giro, Tagesgeld, Karten, Bargeld)"), wealth.liquid)
                    line(String(localized: "Depots (Kurswert)"), wealth.depots)
                    if wealth.tangible != 0 { line(String(localized: "Sachwerte (eigene Schätzung)"), wealth.tangible) }
                    if wealth.loans != 0 { line(String(localized: "Kredite und Darlehen (Restschuld)"), wealth.loans) }
                    line(String(localized: "Saldo"), wealth.total, bold: true)
                }
            }
            if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Hinweise").font(.system(size: 11, weight: .bold)).padding(.top, 6)
                Text(note).font(.system(size: 10)).foregroundStyle(Color(white: 0.3))
            }
            Spacer()
            Divider()
            Text("Selbst erstellt, nicht von einer Bank bestätigt. Nur Euro-Beträge; Umbuchungen zwischen eigenen Konten zählen nicht als Einnahme oder Ausgabe. Die Haushaltsrechnung zählt kategorisierte Buchungen, die Entwicklung alle.")
                .font(.system(size: 8)).foregroundStyle(.secondary)
            if jointCount > 0 {
                Text("Gemeinschaftskonten (\(jointCount)) sind nur mit dem eigenen Anteil eingerechnet.")
                    .font(.system(size: 8)).foregroundStyle(.secondary)
            }
        }
        .padding(40)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    private var table: some View {
        let cols = rows + (rows.count > 1 ? [average].compactMap { $0 } : [])
        return Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 5) {
            GridRow {
                Text(verbatim: "").gridColumnAlignment(.leading)
                ForEach(cols) { Text($0.label).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary) }
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            row(String(localized: "Einnahmen"), cols.map(\.income))
            row(String(localized: "Lebenshaltung (Konsum)"), cols.map(\.consumption))
            row(String(localized: "Sparen und Investieren"), cols.map(\.invested))
            Divider().gridCellUnsizedAxes(.horizontal)
            row(String(localized: "Frei verfügbar"), cols.map(\.free), bold: true)
        }
        .font(.system(size: 10))
    }

    private func row(_ title: String, _ values: [Int64], bold: Bool = false) -> some View {
        GridRow {
            Text(title).fontWeight(bold ? .bold : .regular).gridColumnAlignment(.leading)
            ForEach(Array(values.enumerated()), id: \.offset) { Text(Money.format($0.element)).monospacedDigit().fontWeight(bold ? .bold : .regular) }
        }
    }

    private func statementColumn(_ title: String, _ lines: [HouseholdStatement.Line], _ total: Int64) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 2)
            ForEach(lines) { line($0.name, $0.cents) }
            line(String(localized: "Summe"), total, bold: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func line(_ title: String, _ cents: Int64, bold: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(Money.format(cents)).monospacedDigit()
        }
        .font(.system(size: 10, weight: bold ? .bold : .regular))
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.2)).frame(height: 0.5) }
    }
}
