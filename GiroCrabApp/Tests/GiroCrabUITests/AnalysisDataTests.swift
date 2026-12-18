import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Auswertung (docs/AUSWERTUNG_UI.md): ring slices, drill-down, comparison and periods.
final class AnalysisDataTests: XCTestCase {
    private func category(_ id: Int64, parent: Int64? = nil, total: Int64 = 0, name: String = "K") -> GiroCrabCore.Category {
        GiroCrabCore.Category(id: id, parentId: parent, name: name, editName: name, sfSymbol: "", colorHex: "#34C759", sortOrder: 0,
                              depth: parent == nil ? 0 : 1, path: name, ownTotalCents: total, totalCents: total,
                              transactionCount: 1, budgetCents: nil, role: nil, effectiveRole: total > 0 ? .income : .consumption, inheritedRole: total > 0 ? .income : .consumption)
    }

    /// Everything below one category ("1.0 Buchungen"): the statement lists what is in it, refunds are no source of income.
    func testStatementLooksBelowOneCategoryForEverything() {
        func tree(_ amounts: [Int64: Int64]) -> [GiroCrabCore.Category] {
            [(1, nil, "1.0 Buchungen"), (2, 1, "1.1 Einnahmen"), (3, 2, "Gehalt"), (4, 2, "Zinsen"), (5, 1, "1.2 Ausgaben"),
             (6, 5, "Wohnen & Energie"), (7, 5, "Lebensmittel"), (8, 5, "Versicherungen"), (9, 1, "1.3 Umbuchungen")]
                .map { category($0.0, parent: $0.1, total: amounts[$0.0] ?? 0, name: $0.2) }
        }
        let income = tree([1: 342_000, 2: 320_000, 3: 300_000, 4: 15_000, 5: 2_000, 7: 2_000, 9: 20_000])
        let expenses = tree([1: -175_000, 5: -155_000, 6: -90_000, 7: -40_000, 8: -24_000, 9: -20_000])
        let s = HouseholdStatement.make(income: income, expenses: expenses, months: 1)
        XCTAssertEqual(s.income, [.init(name: "Gehalt", cents: 300_000), .init(name: "Zinsen", cents: 15_000),
                                  .init(name: "Sonstige Einnahmen", cents: 5_000), .init(name: "Erstattungen", cents: 2_000)])
        XCTAssertEqual(s.expenses, [.init(name: "Wohnen und Nebenkosten", cents: 90_000), .init(name: "Versicherungen", cents: 24_000),
                                    .init(name: "Lebenshaltung", cents: 41_000)])
        XCTAssertEqual(s.surplus, 167_000, "transfers count neither way, nothing is lost")
    }

    func testStatementKeepsSeparateMainCategories() {
        let income = [category(1, total: 300_000, name: "Einnahmen"), category(2, parent: 1, total: 300_000, name: "Gehalt"),
                      category(3, total: 0, name: "Wohnen"), category(4, total: 0, name: "Lebensmittel")]
        let expenses = [category(1), category(3, total: -90_000, name: "Wohnen"), category(4, total: -40_000, name: "Lebensmittel"),
                        category(5, parent: 4, total: -40_000, name: "Autohof-Imbiss")]
        let s = HouseholdStatement.make(income: income, expenses: expenses, months: 1)
        XCTAssertEqual(s.income, [.init(name: "Gehalt", cents: 300_000)])
        XCTAssertEqual(s.expenses, [.init(name: "Wohnen und Nebenkosten", cents: 90_000), .init(name: "Lebenshaltung", cents: 40_000)])
    }

    func testTopLevelSlicesAreLargestFirstAndKnowTheirChildren() {
        let now = [category(1, total: -30_000, name: "Wohnen"), category(2, total: -50_000, name: "Lebensmittel"),
                   category(3, parent: 2, total: -20_000, name: "Supermarkt"), category(4, total: 0, name: "Leer")]
        let slices = AnalysisData.slices(now, previous: [], parent: nil, expenses: true)
        XCTAssertEqual(slices.map(\.id), [2, 1], "empty categories leave the ring, the largest comes first")
        XCTAssertEqual(slices.first?.cents, 50_000, "expenses are shown as positive amounts")
        XCTAssertTrue(slices[0].hasChildren)
        XCTAssertFalse(slices[1].hasChildren)
    }

    func testDrillDownShowsTheSubcategoriesOnly() {
        let now = [category(2, total: -50_000), category(3, parent: 2, total: -20_000), category(5, parent: 2, total: -30_000)]
        XCTAssertEqual(AnalysisData.slices(now, previous: [], parent: 2, expenses: true).map(\.id), [5, 3])
    }

    func testComparisonAgainstThePreviousPeriod() {
        let now = [category(1, total: -11_000)]
        let before = [category(1, total: -10_000)]
        let slice = AnalysisData.slices(now, previous: before, parent: nil, expenses: true)[0]
        XCTAssertEqual(slice.previousCents, 10_000)
        XCTAssertEqual(slice.change ?? 0, 10, accuracy: 0.001)
        XCTAssertNil(AnalysisData.change(5_000, nil), "nothing to compare with: no percentage")
        XCTAssertNil(AnalysisData.change(5_000, 0))
    }

    func testIncomeUsesPositiveTotals() {
        let now = [category(1, total: 300_000, name: "Gehalt"), category(2, total: -4_000)]
        XCTAssertEqual(AnalysisData.slices(now, previous: [], parent: nil, expenses: false).map(\.id), [1])
        XCTAssertEqual(AnalysisData.total(now, expenses: false), 300_000)
    }

    func testBreadcrumbPathFromTheTop() {
        let all = [category(2, name: "Lebensmittel"), category(3, parent: 2, name: "Supermarkt")]
            .map { $0 }
        XCTAssertEqual(AnalysisData.path(to: 3, in: all).map(\.id), [2, 3])
        XCTAssertTrue(AnalysisData.path(to: nil, in: all).isEmpty)
    }

    func testPeriodsAndComparisonRanges() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 15))!
        let month = AnalysisPeriod.thisMonth.range(now: now, calendar: calendar)
        XCTAssertEqual(month.fromISO, "2026-03-01")
        XCTAssertEqual(month.toISO, "2026-03-31")
        XCTAssertEqual(month.shifted(by: .previousPeriod).fromISO, "2026-02-01")
        XCTAssertEqual(month.shifted(by: .previousPeriod).toISO, "2026-02-28")
        XCTAssertEqual(month.shifted(by: .previousYear).fromISO, "2025-03-01")
        let lastYear = AnalysisPeriod.lastYear.range(now: now, calendar: calendar)
        XCTAssertEqual(lastYear.fromISO, "2025-01-01")
        XCTAssertEqual(lastYear.toISO, "2025-12-31")
        let months = month.lastTwelveMonths()
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.first?.fromISO, "2025-04-01")
        XCTAssertEqual(months.last?.fromISO, "2026-03-01")
    }

}
