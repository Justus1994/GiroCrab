import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Sparpläne "Blick in die Zukunft" (docs/SPARPLAENE_UI.md).
final class SavingsProjectionTests: XCTestCase {
    func testWithoutReturnTheValueIsWhatWasPaidIn() {
        let years = SavingsProjection.years(start: 100_000, monthly: 10_000, yearlyPercent: 0, years: 2)
        XCTAssertEqual(years.map(\.year), [0, 1, 2])
        XCTAssertEqual(years.last?.paidIn, 100_000 + 24 * 10_000)
        XCTAssertEqual(years.last?.value, years.last?.paidIn)
    }

    func testReturnGrowsAboveWhatWasPaidIn() {
        // 750 € a month for 20 years at 5 %: about 308.000 €
        let end = SavingsProjection.years(start: 0, monthly: 75_000, yearlyPercent: 5, years: 20).last!
        XCTAssertEqual(end.paidIn, 18_000_000)
        XCTAssertEqual(Double(end.value) / 100, 308_000, accuracy: 2_000)
    }

    func testSavingsRateNeedsIncome() {
        XCTAssertEqual(SavingsProjection.savingsRate(MonthFlow(month: "2026-11", consumptionCents: 0, investmentCents: 75_000, incomeCents: 500_000)) ?? 0, 15, accuracy: 0.001)
        XCTAssertNil(SavingsProjection.savingsRate(MonthFlow(month: "2026-11", consumptionCents: 0, investmentCents: 75_000, incomeCents: 0)))
    }
}
