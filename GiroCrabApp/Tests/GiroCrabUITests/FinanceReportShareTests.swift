import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// „Für die Bank“: joint accounts count with the own share only (#2291, e.g. a joint rental account).
@MainActor
final class FinanceReportShareTests: XCTestCase {
    func testSharesRoundTripAndIgnoreFullOrBrokenValues() {
        XCTAssertEqual(FinanceReport.shares("12:50,15:33"), [12: 50, 15: 33])
        XCTAssertEqual(FinanceReport.shares("12:100,13:0,x:50,14"), [:])
        XCTAssertEqual(FinanceReport.encodeShares([15: 33, 12: 50, 9: 100]), "12:50,15:33")
    }

    func testOwnPartIsRoundedToTheCent() {
        XCTAssertEqual(FinanceReport.part(10_001, 50), 5_001)
        XCTAssertEqual(FinanceReport.part(-10_001, 50), -5_001)
        XCTAssertEqual(FinanceReport.part(30_000, 33), 9_900)
        XCTAssertEqual(FinanceReport.part(12_345, 100), 12_345)
    }

    func testGroupsByShare() {
        let g = FinanceReport.groups([1, 2, 3], share: [2: 50])
        XCTAssertEqual(g.map(\.percent), [100, 50])
        XCTAssertEqual(Set(g[0].ids), [1, 3])
        XCTAssertEqual(g[1].ids, [2])
    }

    func testWealthCountsTheOwnShareOfAJointAccount() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let eur = model.allAccounts.filter { $0.currency == "EUR" && $0.kind != .loan && $0.kind != .brokerage }
        let joint = try XCTUnwrap(eur.first { $0.balanceCents != 0 })
        let full = FinanceReport.wealth([joint], tangible: { _ in false })
        let half = FinanceReport.wealth([joint], tangible: { _ in false }, share: [joint.id: 50])
        XCTAssertEqual(half.liquid, FinanceReport.part(full.liquid, 50))
    }

    func testCategoriesOfShareGroupsAreScaledAndAdded() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        var c = try XCTUnwrap(model.categories.first)
        c.totalCents = 10_000
        c.ownTotalCents = 10_000
        let merged = FinanceReport.merged([(100, [c]), (50, [c])])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].totalCents, 15_000)
        XCTAssertEqual(merged[0].ownTotalCents, 15_000)
    }
}
