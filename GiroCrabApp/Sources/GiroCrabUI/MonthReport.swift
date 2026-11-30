import SwiftUI
import GiroCrabCore

/// „Monat als PDF“ in der Auswertung (docs/AUSWERTUNG_UI.md): one printable page for a month – income
/// against expenses, the change against the month before and the largest single expenses.
struct MonthReport: Equatable {
    let title: String
    let now: HouseholdStatement.Statement
    let before: HouseholdStatement.Statement
    let largest: [(name: String, day: String, cents: Int64)]

    static func == (a: MonthReport, b: MonthReport) -> Bool {
        a.title == b.title && a.now == b.now && a.before == b.before && a.largest.map(\.cents) == b.largest.map(\.cents)
    }

    /// The largest expenses of the rows, biggest first.
    static func largest(_ rows: [Booking], limit: Int = 5) -> [(name: String, day: String, cents: Int64)] {
        rows.filter { $0.amountCents < 0 && $0.flow != .transfer }
            .sorted { $0.amountCents < $1.amountCents }
            .prefix(limit)
            .map { (name: $0.merchant.name.isEmpty ? $0.counterparty : $0.merchant.name, day: $0.bookingDate, cents: -$0.amountCents) }
    }
}

struct MonthReportPage: View {
    let report: MonthReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Monatsbericht \(report.title)").font(.system(size: 20, weight: .bold))
            Text("Erstellt am \(Date().formatted(date: .long, time: .omitted))").font(.system(size: 10)).foregroundStyle(.secondary)
            HStack(spacing: 24) {
                figure(String(localized: "Einnahmen"), report.now.incomeTotal, report.before.incomeTotal)
                figure(String(localized: "Ausgaben"), report.now.expenseTotal, report.before.expenseTotal)
                figure(String(localized: "Übrig"), report.now.surplus, report.before.surplus)
            }
            .padding(.vertical, 6)
            HStack(alignment: .top, spacing: 20) {
                column(String(localized: "Einnahmen"), report.now.income)
                column(String(localized: "Ausgaben"), report.now.expenses)
            }
            Text("Größte Ausgaben").font(.system(size: 11, weight: .bold)).padding(.top, 6)
            ForEach(Array(report.largest.enumerated()), id: \.offset) { _, row in
                HStack {
                    Text(row.name)
                    Text(DateText.medium(row.day)).foregroundStyle(.secondary)
                    Spacer()
                    Text(Money.format(row.cents)).monospacedDigit()
                }
                .font(.system(size: 10))
                .padding(.vertical, 2)
            }
            Spacer()
            Text("Nur Euro-Beträge; Umbuchungen zwischen eigenen Konten zählen nicht.").font(.system(size: 8)).foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(width: FinanceReportPage.size.width, height: FinanceReportPage.size.height, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    private func figure(_ title: String, _ now: Int64, _ before: Int64) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9)).foregroundStyle(.secondary)
            Text(Money.format(now)).font(.system(size: 16, weight: .semibold)).monospacedDigit()
            if before != 0 {
                let change = Double(now - before) / Double(abs(before)) * 100
                Text(verbatim: "\(change >= 0 ? "+" : "−")\(abs(change).formatted(.number.precision(.fractionLength(0)))) % " + String(localized: "ggü. Vormonat"))
                    .font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
    }

    private func column(_ title: String, _ lines: [HouseholdStatement.Line]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).padding(.bottom, 2)
            ForEach(lines) { l in
                HStack { Text(l.name); Spacer(); Text(Money.format(l.cents)).monospacedDigit() }
                    .font(.system(size: 10)).padding(.vertical, 3)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.2)).frame(height: 0.5) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

extension AppModel {
    /// Loads and saves the month report for the month around `date` (accounts of the sidebar selection).
    func saveMonthReport(for date: Date = Date()) async {
        let calendar = Calendar.current
        let range = AnalysisRange(from: calendar.dateInterval(of: .month, for: date)!.start, unit: .month, calendar: calendar)
        let previous = range.shifted(by: .previousPeriod)
        let accounts = currentFilter.accountIds
        var filter = currentFilter
        filter.categoryId = nil
        filter.uncategorizedOnly = false
        filter.search = nil
        filter.dateFrom = range.fromISO
        filter.dateTo = range.toISO
        filter.limit = 5000
        filter.offset = 0
        filter.scope = .all
        filter.direction = .expense
        filter.categoryRanges = []
        let f = filter
        let result = try? await vaultOffMain { vault -> (HouseholdStatement.Statement, HouseholdStatement.Statement, [Booking]) in
            func statement(_ r: AnalysisRange) throws -> HouseholdStatement.Statement {
                func c(_ d: BookingDirection) throws -> [GiroCrabCore.Category] {
                    try vault.listCategoriesFilteredAmount(dateFrom: r.fromISO, dateTo: r.toISO, accountIds: accounts, checked: nil, direction: d,
                                                           amountMinCents: nil, amountMaxCents: nil, tagIds: [], untaggedOnly: false)
                }
                return HouseholdStatement.make(income: try c(.income), expenses: try c(.expense), months: 1)
            }
            return (try statement(range), try statement(previous), try vault.listTransactions(filter: f).transactions)
        }
        guard let (now, before, rows) = result ?? nil else { return }
        let title = range.from.formatted(.dateTime.month(.wide).year())
        let report = MonthReport(title: title, now: now, before: before, largest: MonthReport.largest(rows))
        guard let data = PDFPage.data(of: MonthReportPage(report: report).environment(\.colorScheme, .light),
                                      size: FinanceReportPage.size) else { return }
        presentExportFile(data: data, format: .pdf, filename: String(localized: "Monatsbericht \(title)") + ".pdf")
    }
}
