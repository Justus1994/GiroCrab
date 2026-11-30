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
    static func wealth(_ accounts: [Account], tangible: (Int64) -> Bool) -> Wealth {
        var w = Wealth()
        for a in accounts where a.currency == "EUR" {
            switch a.kind {
            case .loan: w.loans += a.balanceCents
            case .brokerage: if tangible(a.id) { w.tangible += a.balanceCents } else { w.depots += a.balanceCents }
            default: w.liquid += a.balanceCents
            }
        }
        return w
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
                          wealth: showWealth ? FinanceReport.wealth(accounts, tangible: model.isTangible) : nil,
                          note: note)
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
                            Toggle(isOn: Binding(get: { !excluded.contains(a.id) }, set: { setIncluded([a.id], $0) })) {
                                Text(a.name).appFont(.callout).sensitive()
                            }
                            .padding(.leading, 18)
                        }
                    }
                    Text("\(accounts.count) von \(model.allAccounts.count) Konten einbezogen").appFont(.caption).foregroundStyle(Theme.secondary)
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
        .task(id: "\(years)#\(excludedRaw)#\(model.allAccounts.count)") { await load() }
    }

    private func load() async {
        let ids = accounts.map(\.id)
        let windows = FinanceReport.windows(years: years, today: Date())
        let result = try? await model.vaultOffMain { vault -> ([FinanceReport.Year], HouseholdStatement.Statement?) in
            let years = try windows.map { w in
                FinanceReport.year(label: w.label, flow: try vault.selectionFlowForTotals(accountIds: ids, dateFrom: w.from, dateTo: w.to))
            }
            // the household calculation of the last twelve months, as a monthly average
            guard let last = windows.last else { return (years, nil) }
            func categories(_ d: BookingDirection) throws -> [GiroCrabCore.Category] {
                try vault.listCategoriesFilteredAmount(dateFrom: last.from, dateTo: last.to, accountIds: ids, checked: nil, direction: d,
                                                       amountMinCents: nil, amountMaxCents: nil, tagIds: [], untaggedOnly: false)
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
