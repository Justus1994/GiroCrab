import SwiftUI
import Charts
import GiroCrabCore
#if os(macOS)
import AppKit
#endif

/// Auswertung (top tab next to the booking scopes): where the money went, as a ring of the
/// categories with a drill-down into subcategories, the comparison with the previous period or
/// year, the last twelve months and a PDF of what is shown. Design page: docs/AUSWERTUNG_UI.md.
struct AnalysisView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("analysis.period") private var period: AnalysisPeriod = .thisMonth
    @AppStorage("analysis.comparison") private var comparison: AnalysisComparison = .previousYear
    /// The tab that is open (`AnalysisTab`).
    @AppStorage(AnalysisTab.key) private var tabRaw = AnalysisTab.book.raw
    @AppStorage(BookAccounts.key) private var accountsRaw = BookAccounts.standard
    @State private var bookYear = Calendar.current.component(.year, from: Date())
    @State private var book: MonthData?
    /// Bumped when something the Haushaltsbuch keeps in the vault changed.
    @State private var bookRevision = 0
    @State private var statement: HouseholdStatement.Statement?
    @State private var parent: Int64?
    @State private var loaded: Loaded?
    @State private var angle: Double?
    @State private var picked: Int64?

    struct MonthTotal: Equatable, Identifiable {
        let start: Date
        let cents: Int64
        var id: Date { start }
    }

    struct Loaded: Equatable {
        var now: [GiroCrabCore.Category]
        var before: [GiroCrabCore.Category]
        var months: [MonthTotal]
    }

    private struct LoadKey: Equatable {
        let period: AnalysisPeriod
        let comparison: AnalysisComparison
        let expenses: Bool
        let accounts: [Int64]
        let categories: [GiroCrabCore.Category]
    }

    private struct BookKey: Equatable {
        let year: Int
        let revision: Int
        let totals: Int
        let accounts: [Int64]
        let categories: [GiroCrabCore.Category]
    }

    /// A person or merchant that is gone leads back to the Haushaltsbuch.
    private var tab: AnalysisTab {
        let tab = AnalysisTab(raw: tabRaw)
        guard let book else { return tab }
        switch tab {
        case .person(let key): return tabPersons.contains { $0.key == key } ? tab : .book
        case .pinned(let i): return book.pinnedMerchants.indices.contains(i) ? tab : .merchants
        default: return tab
        }
    }
    /// „Ausgaben“ and „Einnahmen“ share one view, „GuV“ and „Für die Bank“ have their own.
    private var expenses: Bool { tab != .income }
    private var showsStatement: Bool { tab == .statement }
    private var showsBank: Bool { tab == .bank }

    private var slices: [AnalysisSlice] {
        guard let loaded else { return [] }
        return AnalysisData.slices(loaded.now, previous: loaded.before, parent: parent, expenses: expenses)
    }

    private var total: Int64 { slices.reduce(0) { $0 + $1.cents } }
    private var previousTotal: Int64? {
        let values = slices.compactMap(\.previousCents)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var body: some View {
        VStack(spacing: 0) {
            AnalysisTabBar(tab: tab, persons: tabPersons, pinned: pinnedNames) { tabRaw = $0.raw }
            if tab.isBook {
                HouseholdBookView(data: book, tab: tab, year: $bookYear, open: { tabRaw = $0.raw }, changed: { bookRevision += 1 })
            } else {
                ScrollView { pages }
            }
        }
        .task(id: BookKey(year: bookYear, revision: bookRevision, totals: model.totalsVersion,
                          accounts: model.currentFilter.accountIds, categories: model.categories)) {
            if let loaded = await model.loadMonthData(year: bookYear), !Task.isCancelled { book = loaded }
        }
        .task(id: LoadKey(period: period, comparison: comparison, expenses: expenses,
                          accounts: model.currentFilter.accountIds, categories: model.categories)) { await load() }
        .onChange(of: expenses) { parent = nil; picked = nil }
        // a category chosen in the sidebar opens it here: the Auswertung stays, now for that category
        .onChange(of: model.sidebarSelection, initial: true) { _, selection in
            guard case .category(let id)? = selection, let c = model.categories.first(where: { $0.id == id }) else {
                if parent != nil { parent = nil; picked = nil }
                return
            }
            let hasChildren = model.categories.contains { $0.parentId == id }
            parent = hasChildren ? id : c.parentId
            picked = hasChildren ? nil : id
        }
        .task(id: "\(showsStatement)#\(period)#\(model.currentFilter.accountIds)#\(model.categories.count)") {
            if showsStatement { await loadStatement() }
        }
        .bookingOutputSheets()
    }

    /// Only persons with an account that counts: cash of both needs no tab while cash is left out.
    private var tabPersons: [MonthMatrix.Person] {
        guard let book else { return [] }
        let ids = book.countedAccounts(BookAccounts.decode(accountsRaw))
        return book.persons.filter { p in ids.contains { book.accountPersons[$0] == p.key } }
    }

    private var pinnedNames: [String] {
        guard let book else { return [] }
        let names = Dictionary(book.merchants.map { ($0.key, $0.name) }, uniquingKeysWith: { a, _ in a })
        return book.pinnedMerchants.map { names[$0] ?? $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    private var pages: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if showsBank {
                FinanceReportSheet(embedded: true)
            } else if showsStatement {
                if let statement { StatementView(statement: statement, period: period.title) }
            } else {
                breadcrumb
                // ring beside the table where it fits, else above it (narrow iPad, iPhone)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) {
                        ring.frame(width: 340)
                        table.frame(minWidth: 380, maxWidth: .infinity)
                    }
                    VStack(alignment: .leading, spacing: 20) {
                        ring.frame(maxWidth: 340).frame(maxWidth: .infinity)
                        table
                    }
                }
                monthChart
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tab.title).appFont(.title2, weight: .bold)
                Text(showsBank ? "Eine Übersicht deiner Finanzen zum Vorlegen, aus den Konten, die du links ankreuzt."
                     : showsStatement ? "Einnahmen links, Ausgaben rechts, darunter was übrig bleibt."
                     : expenses ? "Wofür ging das Geld? Ein Klick auf einen Teil zeigt mehr, Unterkategorien öffnen sich mit ›."
                     : "Woher kam das Geld? Ein Klick auf einen Teil zeigt mehr, Unterkategorien öffnen sich mit ›.")
                    .appFont(.callout).foregroundStyle(Theme.secondary)
            }
            // the bank overview brings its own period and accounts
            if !showsBank {
            HStack(spacing: 10) {
                Picker("Zeitraum", selection: $period) {
                    ForEach(AnalysisPeriod.allCases) { Text($0.title).tag($0) }
                }
                .frame(width: 220)
                Picker("Vergleich mit", selection: $comparison) {
                    ForEach(AnalysisComparison.allCases) { Text($0.title).tag($0) }
                }
                .frame(width: 220)
                Spacer()
                Button("Monat als PDF …", systemImage: "calendar") { Task { await model.saveMonthReport() } }
                    .help("Monatsbericht des laufenden Monats: Einnahmen, Ausgaben, Vergleich zum Vormonat, größte Ausgaben")
                Button("Als PDF sichern …", systemImage: "arrow.down.doc") { savePDF() }
                    .disabled(slices.isEmpty)
            }
            }
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            Button(expenses ? "Alle Ausgaben" : "Alle Einnahmen") { parent = nil; picked = nil }
                .buttonStyle(.plain)
                .foregroundStyle(parent == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.accent))
            ForEach(AnalysisData.path(to: parent, in: model.categories), id: \.id) { c in
                Text(verbatim: "›").foregroundStyle(Theme.tertiary)
                Button(c.name) { parent = c.id; picked = nil }
                    .buttonStyle(.plain)
                    .foregroundStyle(c.id == parent ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.accent))
                    .sensitive(.labels)
            }
        }
        .appFont(.callout, weight: .medium)
    }

    private var ring: some View {
        let items = slices
        return Chart(items) { s in
            SectorMark(angle: .value("Betrag", Double(s.cents)),
                       innerRadius: .ratio(0.62),
                       outerRadius: .ratio(picked == s.id ? 1 : 0.94),
                       angularInset: 1.5)
                .cornerRadius(3)
                .foregroundStyle(color(s))
                .opacity(picked == nil || picked == s.id ? 1 : 0.5)
        }
        .chartLegend(.hidden)
        .chartAngleSelection(value: $angle)
        .onChange(of: angle) { if let angle { picked = slice(at: angle, in: items)?.id } }
        .chartBackground { _ in center }
        .frame(height: 340)
        .sensitive(.amounts)
        .accessibilityLabel(Text("Ringdiagramm der Kategorien"))
        .overlay(alignment: .topTrailing) {
            if let id = picked, let s = items.first(where: { $0.id == id }) { info(s) }
        }
    }

    private var center: some View {
        VStack(spacing: 2) {
            Text(expenses ? "Ausgaben" : "Einnahmen").appFont(.caption).foregroundStyle(Theme.secondary)
            Text(Money.format(total)).appFont(.title2, weight: .semibold, monospacedDigit: true)
                .sensitive(.amounts)
            if let change = AnalysisData.change(total, previousTotal) {
                ChangeLabel(change: change, expenses: expenses, suffix: comparison.title)
            }
        }
    }

    private func info(_ s: AnalysisSlice) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s.name).appFont(.callout, weight: .semibold).sensitive(.labels)
            Text(Money.format(s.cents)).appFont(.callout, monospacedDigit: true).sensitive(.amounts)
            if let prev = s.previousCents {
                Text("\(comparison.title): \(Money.format(prev))").appFont(.caption).foregroundStyle(Theme.secondary)
                    .sensitive(.amounts)
            }
            if s.hasChildren {
                Button("Unterkategorien ›") { parent = s.id; picked = nil }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent).appFont(.caption, weight: .medium)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card).shadow(color: .black.opacity(0.12), radius: 8, y: 3))
        .frame(maxWidth: 200, alignment: .leading)
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Kategorie").frame(maxWidth: .infinity, alignment: .leading)
                Text("Betrag").frame(width: 100, alignment: .trailing)
                Text("Anteil").frame(width: 60, alignment: .trailing)
                Text(comparison.title).frame(width: 80, alignment: .trailing)
            }
            .appFont(.caption, weight: .semibold).foregroundStyle(Theme.secondary)
            .padding(.vertical, 6)
            Divider()
            if loaded != nil, slices.isEmpty {
                Text("Keine Buchungen in diesem Zeitraum.").appFont(.callout).foregroundStyle(Theme.secondary)
                    .padding(.vertical, 16)
            }
            ForEach(slices) { s in
                Button { if s.hasChildren { parent = s.id; picked = nil } else { picked = s.id } } label: {
                    HStack {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3).fill(color(s)).frame(width: 10, height: 10)
                            Text(s.name).lineLimit(1).sensitive(.labels).layoutPriority(1)
                            if s.hasChildren { Image(systemName: "chevron.right").appFont(.caption2).foregroundStyle(Theme.tertiary) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                        Text(Money.format(s.cents)).frame(width: 100, alignment: .trailing).sensitive(.amounts)
                        Text(share(s)).frame(width: 60, alignment: .trailing).foregroundStyle(Theme.secondary)
                        Group {
                            if let change = s.change { ChangeLabel(change: change, expenses: expenses) } else { Text(verbatim: "–").foregroundStyle(Theme.tertiary) }
                        }
                        .frame(width: 80, alignment: .trailing)
                    }
                    .appFont(.callout, monospacedDigit: true)
                    .padding(.vertical, 7).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 7).fill(picked == s.id ? Theme.accent.opacity(0.1) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider()
            }
            if !slices.isEmpty {
                HStack {
                    Text("Summe").frame(maxWidth: .infinity, alignment: .leading)
                    Text(Money.format(total)).frame(width: 100, alignment: .trailing).sensitive(.amounts)
                    Text(verbatim: "100 %").frame(width: 60, alignment: .trailing)
                    Group {
                        if let change = AnalysisData.change(total, previousTotal) { ChangeLabel(change: change, expenses: expenses) } else { Text(verbatim: "") }
                    }
                    .frame(width: 80, alignment: .trailing)
                }
                .appFont(.callout, weight: .semibold, monospacedDigit: true)
                .padding(.vertical, 8).padding(.horizontal, 6)
            }
        }
    }

    private var monthChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text(expenses ? "Ausgaben der letzten 12 Monate" : "Einnahmen der letzten 12 Monate")
                .appFont(.callout, weight: .semibold)
            Chart(loaded?.months ?? []) { m in
                BarMark(x: .value("Monat", m.start, unit: .month), y: .value("Betrag", Double(m.cents)))
                    .foregroundStyle(inPeriod(m.start) ? Theme.accent : Theme.secondary.opacity(0.25))
                    .cornerRadius(3)
            }
            .chartXAxis { AxisMarks(values: .stride(by: .month)) { AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
            .chartYAxis { AxisMarks { AxisGridLine() } }
            .frame(height: 120)
            .sensitive(.amounts)
        }
    }

    // MARK: - Helpers

    private func color(_ s: AnalysisSlice) -> Color { s.colorHex.isEmpty ? Theme.secondary : Color(hex: s.colorHex) }

    private func share(_ s: AnalysisSlice) -> String {
        guard total > 0 else { return "" }
        return (Double(s.cents) / Double(total)).formatted(.percent.precision(.fractionLength(1)))
    }

    private func inPeriod(_ month: Date) -> Bool {
        let r = period.range(now: Date())
        return month >= r.from && month <= r.to
    }

    private func slice(at value: Double, in items: [AnalysisSlice]) -> AnalysisSlice? {
        var sum = 0.0
        for s in items {
            sum += Double(s.cents)
            if value <= sum { return s }
        }
        return items.last
    }

    private func load() async {
        let accounts = model.currentFilter.accountIds
        let range = period.range(now: Date())
        let previous = range.shifted(by: comparison)
        let months = range.lastTwelveMonths()
        let exp = expenses
        let direction: BookingDirection = exp ? .expense : .income
        let result = try? await model.vaultOffMain { vault -> Loaded in
            func categories(_ r: AnalysisRange) throws -> [GiroCrabCore.Category] {
                try vault.listCategoriesFilteredAmount(dateFrom: r.fromISO, dateTo: r.toISO, accountIds: accounts, checked: nil,
                                                       direction: direction, amountMinCents: nil, amountMaxCents: nil,
                                                       tagIds: [], untaggedOnly: false)
            }
            let now = try categories(range)
            let before = try categories(previous)
            let totals = try months.map { MonthTotal(start: $0.from, cents: AnalysisData.total(try categories($0), expenses: exp)) }
            return Loaded(now: now, before: before, months: totals)
        }
        if let result = result ?? nil { loaded = result }
    }

    private func loadStatement() async {
        let accounts = model.currentFilter.accountIds
        let range = period.range(now: Date())
        let result = try? await model.vaultOffMain { vault -> HouseholdStatement.Statement in
            func categories(_ d: BookingDirection) throws -> [GiroCrabCore.Category] {
                try vault.listCategoriesFilteredAmount(dateFrom: range.fromISO, dateTo: range.toISO, accountIds: accounts, checked: nil,
                                                       direction: d, amountMinCents: nil, amountMaxCents: nil, tagIds: [], untaggedOnly: false)
            }
            return HouseholdStatement.make(income: try categories(.income), expenses: try categories(.expense), months: 1)
        }
        if let result = result ?? nil { statement = result }
    }

    private func savePDF() {
        let page = AnalysisPrintPage(title: expenses ? String(localized: "Ausgaben") : String(localized: "Einnahmen"),
                                     period: period.title, comparison: comparison.title,
                                     path: AnalysisData.path(to: parent, in: model.categories).map(\.name),
                                     slices: slices, total: total, previousTotal: previousTotal, expenses: expenses)
            .environment(\.colorScheme, .light)
        guard let data = PDFPage.data(of: page, size: AnalysisPrintPage.size) else { return }
        model.presentExportFile(data: data, format: .pdf, filename: String(localized: "Auswertung") + ".pdf")
    }
}

/// ▲ / ▼ with the percentage; for expenses more is orange (spent more), for income green.
private struct ChangeLabel: View {
    let change: Double
    let expenses: Bool
    var suffix: String?

    var body: some View {
        let up = change > 0.5, down = change < -0.5
        let good = expenses ? down : up
        let bad = expenses ? up : down
        let text = "\(up ? "▲" : down ? "▼" : "●") \(abs(change).formatted(.number.precision(.fractionLength(0)))) %"
        Text(verbatim: suffix.map { "\(text) · \($0)" } ?? text)
            .appFont(.caption, weight: .semibold, monospacedDigit: true)
            .foregroundStyle(good ? Theme.inflow : bad ? Theme.warning : Theme.secondary)
            .accessibilityLabel(Text(verbatim: "\(change > 0 ? String(localized: "mehr") : String(localized: "weniger")) \(abs(change).formatted(.number.precision(.fractionLength(0)))) %"))
    }
}

/// The PDF page of the Auswertung: title, filters, ring and table on A4, light, with the date.
private struct AnalysisPrintPage: View {
    let title: String
    let period: String
    let comparison: String
    let path: [String]
    let slices: [AnalysisSlice]
    let total: Int64
    let previousTotal: Int64?
    let expenses: Bool

    static let size = CGSize(width: 595, height: 842)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Auswertung · \(title)").font(.system(size: 20, weight: .bold))
            Text(([period] + path).joined(separator: " › ") + " · " + String(localized: "Vergleich: \(comparison)"))
                .font(.system(size: 10)).foregroundStyle(.secondary)
            HStack(alignment: .center, spacing: 24) {
                Chart(slices) { s in
                    SectorMark(angle: .value("Betrag", Double(s.cents)), innerRadius: .ratio(0.6), angularInset: 1)
                        .foregroundStyle(s.colorHex.isEmpty ? Color.gray : Color(hex: s.colorHex))
                }
                .chartLegend(.hidden)
                .frame(width: 200, height: 200)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Money.format(total)).font(.system(size: 22, weight: .semibold)).monospacedDigit()
                    if let change = AnalysisData.change(total, previousTotal) {
                        Text(verbatim: "\(change >= 0 ? "+" : "−")\(abs(change).formatted(.number.precision(.fractionLength(0)))) % · \(comparison)")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }
            VStack(spacing: 0) {
                ForEach(slices) { s in
                    HStack {
                        RoundedRectangle(cornerRadius: 2).fill(s.colorHex.isEmpty ? Color.gray : Color(hex: s.colorHex)).frame(width: 8, height: 8)
                        Text(s.name)
                        Spacer()
                        Text(Money.format(s.cents)).monospacedDigit()
                        Text(total > 0 ? (Double(s.cents) / Double(total)).formatted(.percent.precision(.fractionLength(1))) : "")
                            .monospacedDigit().foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
                        Text(s.change.map { "\($0 >= 0 ? "+" : "−")\(abs($0).formatted(.number.precision(.fractionLength(0)))) %" } ?? "–")
                            .monospacedDigit().foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
                    }
                    .font(.system(size: 10))
                    .padding(.vertical, 4)
                    Divider()
                }
            }
            Spacer()
            Text("Erstellt mit GiroCrab am \(Date().formatted(date: .long, time: .omitted)) aus den eigenen Kontodaten.")
                .font(.system(size: 8)).foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.white)
    }

}

/// One A4 page drawn from a SwiftUI view into PDF data (Auswertung, Finanzübersicht, Steuer).
enum PDFPage {
    @MainActor
    static func data(of page: some View, size: CGSize) -> Data? {
        let renderer = ImageRenderer(content: page)
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        renderer.render { _, draw in
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}

/// Income on the left, expenses on the right, what is left below: a private income statement.
struct StatementView: View {
    let statement: HouseholdStatement.Statement
    let period: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 24) {
                column(String(localized: "Einnahmen"), statement.income, total: statement.incomeTotal, tint: Theme.inflow)
                column(String(localized: "Ausgaben"), statement.expenses, total: statement.expenseTotal, tint: Theme.outflow)
            }
            HStack {
                Text("Überschuss \(period)").appFont(.headline)
                Spacer()
                Text(Money.signed(statement.surplus)).appFont(.title3, weight: .bold, monospacedDigit: true)
                    .foregroundStyle(statement.surplus >= 0 ? Theme.inflow : Theme.warning).sensitive(.amounts)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.systemSurface))
            Text("Umbuchungen zwischen eigenen Konten zählen weder als Einnahme noch als Ausgabe. Die Ausgaben sind gruppiert wie in der Haushaltsrechnung einer Bank.")
                .appFont(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func column(_ title: String, _ lines: [HouseholdStatement.Line], total: Int64, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).appFont(.headline).padding(.bottom, 6)
            ForEach(lines) { l in
                HStack {
                    Text(l.name).sensitive(.labels)
                    Spacer()
                    Text(Money.format(l.cents)).monospacedDigit().sensitive(.amounts)
                }
                .appFont(.callout)
                .padding(.vertical, 6)
                Divider()
            }
            HStack {
                Text("Summe").appFont(.callout, weight: .semibold)
                Spacer()
                Text(Money.format(total)).appFont(.callout, weight: .semibold, monospacedDigit: true).foregroundStyle(tint).sensitive(.amounts)
            }
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
