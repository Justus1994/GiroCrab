// test: serial-defaults (shares UserDefaults.standard across xctest processes)
import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// „Zeiträume der Unterkategorien“ (#425): a main category sums every subcategory in its own period.
@MainActor
final class CategorySubPeriodTests: XCTestCase {
    private let keys = ["period.byCategory", AppModel.subcategoryPeriodsKey, AppModel.lastPeriodKey]

    override func setUp() { keys.forEach { AppDefaults.store.removeObject(forKey: $0) } }
    override func tearDown() { keys.forEach { AppDefaults.store.removeObject(forKey: $0) } }

    func testMainCategoryTakesEachSubcategorysPeriod() async throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let vault = try XCTUnwrap(model.vault)
        let month = Period.previousMonth()
        let (from, to) = month.range
        let count = { (cat: Int64, from: String?, to: String?) -> UInt32 in
            try vault.countTransactions(filter: BookingFilter(
                accountIds: [], categoryId: cat, includeSubcategories: true, uncategorizedOnly: false, search: nil,
                dateFrom: from, dateTo: to, limit: 0, offset: 0, scope: .all, merchantKey: nil, direction: .all,
                checked: nil, wholeDays: false))
        }
        // a subcategory with bookings both in and outside last month
        let all = model.categories
        model.period = month
        let inMonth = Dictionary(uniqueKeysWithValues: model.categories.map { ($0.id, $0.totalCents) })
        model.period = .all
        let sub = try XCTUnwrap(all.first { c in
            c.parentId != nil && inMonth[c.id] != 0 && inMonth[c.id] != c.totalCents
        })
        let main = try XCTUnwrap(all.first { $0.id == sub.parentId })

        model.setCategoryPeriod(month, for: sub.id)
        model.setUsesSubcategoryPeriods(true, for: main.id)
        model.sidebarSelection = .category(main.id)
        XCTAssertEqual(model.period, .all)

        // the list: the main category in full, the subcategory only last month
        let expected = try count(main.id, nil, nil) - count(sub.id, nil, nil) + count(sub.id, from, to)
        XCTAssertEqual(model.page?.totalCount, expected)
        XCTAssertTrue(model.showsSubcategoryPeriods)
        XCTAssertEqual(model.periodSubtitle, String(localized: "Zeiträume der Unterkategorien"))

        // the sidebar sums: the subcategory in its period, the main category adds it up that way
        await model.ownPeriodSumsTask?.value
        XCTAssertEqual(model.categoryOwnPeriodSums[sub.id]?.cents, inMonth[sub.id])
        XCTAssertEqual(model.categoryOwnPeriodSums[main.id]?.cents, main.totalCents - sub.totalCents + (inMonth[sub.id] ?? 0))

        // switched off: the main category is back to one period
        model.setUsesSubcategoryPeriods(false, for: main.id)
        model.reloadBookings()
        XCTAssertEqual(model.page?.totalCount, try count(main.id, nil, nil))
        XCTAssertFalse(model.showsSubcategoryPeriods)
    }
}
