import XCTest
@testable import GiroCrabUI
import GiroCrabCore

/// Prognose (docs/PROGNOSE_UI.md): today's balance plus the recurring payments still to come.
final class ForecastDataTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }

    func testPaymentsChangeTheBalanceOnTheirDay() {
        let points = ForecastData.points(balance: 100_000, today: "2026-11-29", days: 5, payments: [
            .init(day: "2026-12-01", cents: -95_000, name: "Miete"),
            .init(day: "2026-12-03", cents: 342_000, name: "Gehalt"),
        ], calendar: calendar)
        XCTAssertEqual(points.count, 6)
        XCTAssertEqual(points.first, .init(day: "2026-11-29", cents: 100_000))
        XCTAssertEqual(points[2], .init(day: "2026-12-01", cents: 5_000))
        XCTAssertEqual(points.last?.cents, 347_000)
        XCTAssertEqual(ForecastData.lowest(points), .init(day: "2026-12-01", cents: 5_000))
    }

    func testOverduePaymentsCountTodayAndLaterOnesAreLeftOut() {
        let points = ForecastData.points(balance: 10_000, today: "2026-11-29", days: 2, payments: [
            .init(day: "2026-11-20", cents: -1_000, name: "überfällig"),
            .init(day: "2027-02-01", cents: -5_000, name: "später"),
        ], calendar: calendar)
        XCTAssertEqual(points.map(\.cents), [9_000, 9_000, 9_000])
    }

    func testEverydaySpendingLowersTheLineAndWidensTheBand() {
        let points = ForecastData.points(balance: 100_000, today: "2026-11-29", days: 10, payments: [], dailyCents: -2_000)
        XCTAssertEqual(points.first?.cents, 100_000)          // today: the balance as it is
        XCTAssertEqual(points[1].cents, 98_000)
        XCTAssertEqual(points.last?.cents, 80_000)
        XCTAssertEqual(points.first?.lowCents, 100_000)       // no band today
        XCTAssertEqual(points.last?.lowCents, 80_000 - 6_000)  // 30 % of 10 days' spending to each side
        XCTAssertEqual(points.last?.highCents, 80_000 + 6_000)
    }

    func testDailySpendingLeavesOutFixedAndNonConsumption() {
        let rows: [(amountCents: Int64, flow: FlowKind, id: Int64)] = [
            (-9_000, .consumption, 1),   // supermarket
            (-115_000, .consumption, 2), // rent: recurring, in the forecast on its own day
            (-50_000, .investment, 3),   // savings plan
            (-20_000, .transfer, 4),     // own account
            (3_000, .consumption, 5),    // refund
        ]
        XCTAssertEqual(ForecastData.dailySpending(rows, fixedIDs: [2], window: 3), -3_000)
        XCTAssertEqual(ForecastData.dailySpending([], fixedIDs: [], window: 90), 0)
    }

    func testSqueezedForecastKeepsAllDays() {
        // 60 past days, 90 forecast days in a quarter of the width: past 3 parts, forecast 1 part
        let f = BalanceChart.forecastFactor(share: 0.25, pastDays: 60, aheadDays: 90)
        XCTAssertEqual(f * 90, 20, accuracy: 0.001)   // the 90 days take the room of 20 past days
        XCTAssertEqual(BalanceChart.forecastFactor(share: 0, pastDays: 60, aheadDays: 90), 1)   // true length
        XCTAssertEqual(BalanceChart.forecastFactor(share: 0.5, pastDays: 0, aheadDays: 90), 1)  // no history yet
    }
}
