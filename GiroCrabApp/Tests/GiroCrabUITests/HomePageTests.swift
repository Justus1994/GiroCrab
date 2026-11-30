import XCTest
@testable import GiroCrabUI

/// Start page grid, loan arithmetic, emergency folder, tone + accent, header mode, card order.
final class HomePageTests: XCTestCase {
    func testGridFillsGapsNextToLargeTiles() {
        // wide 8×4, then two small 4×2: both go into the column right of the wide tile
        let spans = [(8, 4), (4, 2), (4, 2), (12, 4)].map { (columns: $0.0, rows: $0.1) }
        let spots = HomeGrid.place(spans)
        XCTAssertEqual(spots, [.init(column: 0, row: 0), .init(column: 8, row: 0), .init(column: 8, row: 2), .init(column: 0, row: 4)])
        XCTAssertEqual(HomeGrid.rowCount(spans, spots: spots), 8)
    }

    func testCornerDragSnapsToAllowedSize() {
        let sizes = HomeTileKind.available.sizes  // small, medium, wide
        XCTAssertEqual(HomeTileSize.nearest(columns: 7.6, rows: 4.2, in: sizes), .wide)
        XCTAssertEqual(HomeTileSize.nearest(columns: 4.2, rows: 2.4, in: sizes), .small)
        // „Groß“ is not offered for „Verfügbar“: the nearest offered size wins
        XCTAssertEqual(HomeTileSize.nearest(columns: 8, rows: 6, in: sizes), .wide)
    }

    func testLayoutDecodingFallsBackAndRepairsSizes() {
        XCTAssertEqual(HomeLayoutStore.decode(""), HomeLayoutStore.standard)
        XCTAssertEqual(HomeLayoutStore.decode("not json"), HomeLayoutStore.standard)
        var tile = HomeTile(.emergency)
        tile.size = .full  // not offered for the emergency folder
        let back = HomeLayoutStore.decode(HomeLayoutStore.encode([tile]))
        XCTAssertEqual(back.first?.size, HomeTileKind.emergency.sizes[0])
        XCTAssertEqual(back.first?.id, tile.id)
    }

    func testMoveTileAndSeveralOfOneKind() {
        let a = HomeTile(.budgets), b = HomeTile(.budgets), c = HomeTile(.loan)
        let moved = HomeLayoutStore.move(c.id, to: a.id, in: [a, b, c])
        XCTAssertEqual(moved.map(\.id), [c.id, a.id, b.id])
        XCTAssertEqual(HomeLayoutStore.move(a.id, to: a.id, in: [a, b]).map(\.id), [a.id, b.id])
    }

    func testLoanMonthsAndInterest() {
        // 12.000 € at 0 %, 1.000 € a month: 12 months, no interest
        XCTAssertEqual(HomeData.monthsToRepay(remaining: 1_200_000, monthly: 100_000, ratePpm: 0), 12)
        XCTAssertEqual(HomeData.interestToRepay(remaining: 1_200_000, monthly: 100_000, ratePpm: 0), 0)
        // the payment does not cover 6 % interest on 100.000 € (500 € a month)
        XCTAssertNil(HomeData.monthsToRepay(remaining: 10_000_000, monthly: 40_000, ratePpm: 60_000))
        // a special repayment shortens the loan and saves interest
        let before = HomeData.interestToRepay(remaining: 10_000_000, monthly: 100_000, ratePpm: 40_000)!
        let after = HomeData.interestToRepay(remaining: 9_000_000, monthly: 100_000, ratePpm: 40_000)!
        XCTAssertLessThan(after, before)
        XCTAssertLessThan(HomeData.monthsToRepay(remaining: 9_000_000, monthly: 100_000, ratePpm: 40_000)!,
                          HomeData.monthsToRepay(remaining: 10_000_000, monthly: 100_000, ratePpm: 40_000)!)
        let curve = LoanPlan.curve(remaining: 1_200_000, monthly: 100_000, ratePpm: 0, special: 200_000, planned: true)
        XCTAssertEqual(curve.first?.cents, 1_000_000)
        XCTAssertEqual(curve.last?.cents, 0)
        XCTAssertEqual(curve.count, 11)
    }

    func testDueWithinAWeekAndAffordCheck() {
        var d = HomeData()
        d.payments = [.init(day: "2026-12-01", cents: -5_000, name: "A"), .init(day: "2026-12-20", cents: -9_000, name: "B"),
                      .init(day: "2026-11-25", cents: -1_000, name: "overdue")]
        let due = d.dueWithin(days: 7, today: "2026-11-29")
        XCTAssertEqual(due.map(\.name), ["overdue", "A"])
        XCTAssertEqual(due.first?.day, "2026-11-29")  // overdue counts today
        let low = d.lowest(adding: -100_000, on: "2026-12-02", balance: 50_000, today: "2026-11-29")
        XCTAssertEqual(low?.cents, 50_000 - 1_000 - 5_000 - 100_000 - 9_000)
    }

    func testEmergencyFolderPagesAndReminder() {
        let rows = (1...30).map { EmergencyFolder.Row(title: "Konto \($0)", detail: "") }
        let pages = EmergencyFolder.pages([.init(title: "Konten", rows: rows), .init(title: "Depots", rows: Array(rows.prefix(3)))], perPage: 26)
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[0].first?.rows.count, 25)
        XCTAssertTrue(pages[1].first!.title.contains("Konten"))
        XCTAssertEqual(pages.flatMap { $0 }.reduce(0) { $0 + $1.rows.count }, 33)
        let today = DateText.parseISODay("2026-11-29")!
        XCTAssertTrue(EmergencyFolder.isDue("", today: today))
        XCTAssertTrue(EmergencyFolder.isDue("2025-11-01", today: today))
        XCTAssertFalse(EmergencyFolder.isDue("2026-01-15", today: today))
    }

    func testToneAndAccentCombinationsAreReadable() {
        for tone in DesignTone.allCases where tone != .automatic {
            for accent in DesignAccentChoice.allCases {
                XCTAssertTrue(DesignColors.compose(tone, accent).isReadable, "\(tone) + \(accent)")
            }
        }
        // the plain system appearances stay where they fit, earlier designs map to a pair
        XCTAssertEqual(AppAppearance.of(.automatic, .blue), .system)
        XCTAssertEqual(AppAppearance.of(.dark, .blue), .dark)
        XCTAssertEqual(AppAppearance.of(.warm, .blue), .composed)
        XCTAssertEqual(AppAppearance.ochre.toneAndAccent?.0, .warm)
        XCTAssertEqual(AppAppearance.ochre.toneAndAccent?.1, .ochre)
    }

    func testHeaderModeRoundTrip() {
        for mode in HeaderMode.allCases {
            let s = mode.switches
            XCTAssertEqual(HeaderMode.of(compact: s.compact, statistics: s.statistics, chartCollapsed: s.chartCollapsed), mode)
        }
    }

    func testStreamCardOrder() {
        XCTAssertEqual(StreamCard.order(""), StreamCard.allCases)
        // an old stored card („forecast“, now part of the header chart) is ignored
        XCTAssertEqual(StreamCard.order("budgets,budgets,forecast,nonsense"), [.budgets, .cashflow])
        XCTAssertEqual(StreamCard.move(.budgets, to: .cashflow, in: StreamCard.allCases), [.budgets, .cashflow])
    }
}
