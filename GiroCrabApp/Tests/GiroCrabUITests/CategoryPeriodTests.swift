// test: serial-defaults (shares UserDefaults.standard across xctest processes)
import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Per-category default period (#425).
@MainActor
final class CategoryPeriodTests: XCTestCase {
    private let key = "period.byCategory"

    override func setUp() { clearDefaults() }
    override func tearDown() { clearDefaults() }
    private func clearDefaults() {
        AppDefaults.store.removeObject(forKey: key)
        AppDefaults.store.removeObject(forKey: AppModel.lastPeriodKey)
    }

    func testStorageKeyRoundTrip() {
        let now = Date()
        let menu = Period.menu(now: now).flatMap { $0 } + [.days(7)]
        for p in menu {
            let k = try? XCTUnwrap(p.storageKey(now: now))
            XCTAssertEqual(k.flatMap { Period(storageKey: $0, now: now) }, p)
        }
        XCTAssertNil(Period.custom.storageKey())
        XCTAssertNil(Period(storageKey: "year:9"))
        XCTAssertNil(Period(storageKey: "bogus"))
    }

    func testCategoryKeepsItsOwnPeriod() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let ids = model.categories.map(\.id)
        let (a, b) = (try XCTUnwrap(ids.first), try XCTUnwrap(ids.dropFirst().first))
        let year = Period.menu()[4][0]

        model.sidebarSelection = .category(a)
        model.interactivePeriod = year
        model.sidebarSelection = .category(b)
        model.interactivePeriod = .all
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, year)
        model.sidebarSelection = .category(b)
        XCTAssertEqual(model.period, .all)
        // Without a saved choice the current period stays.
        model.sidebarSelection = .allAccounts
        model.interactivePeriod = .months12
        XCTAssertEqual(model.period, .months12)
    }

    /// A category's own period applies only while it is selected; the other views keep theirs (#425).
    func testCategoryPeriodDoesNotMoveOtherViews() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let ids = model.categories.map(\.id)
        let (a, b) = (try XCTUnwrap(ids.first), try XCTUnwrap(ids.dropFirst().first))
        let year = Period.menu()[4][0]

        model.interactivePeriod = .months12
        model.sidebarSelection = .category(a)
        model.interactivePeriod = year
        model.sidebarSelection = .allAccounts
        XCTAssertEqual(model.period, .months12)
        // a category without its own period shows the general one, not the last category's
        model.sidebarSelection = .category(a)
        model.sidebarSelection = .category(b)
        XCTAssertEqual(model.period, .months12)
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, year)
    }

    /// Every sidebar sum covers its category's own period, whatever the column shows (#425).
    func testSidebarSumsKeepEachCategorysPeriod() async throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let month = Period.previousMonth()
        model.period = month
        let inMonth = try XCTUnwrap(model.categories.first { $0.totalCents != 0 })
        model.period = .all
        model.setCategoryPeriod(month, for: inMonth.id)

        model.sidebarSelection = .category(inMonth.id)
        XCTAssertEqual(model.period, month)
        model.sidebarSelection = .allAccounts
        XCTAssertEqual(model.period, .all)
        await model.ownPeriodSumsTask?.value
        XCTAssertEqual(model.categoryOwnPeriodSums[inMonth.id]?.cents, inMonth.totalCents)
        // the others follow the general period the sums were loaded for
        XCTAssertEqual(Set(model.categoryOwnPeriodSums.keys), [inMonth.id])
    }
}
