// test: serial-defaults (shares UserDefaults.standard across xctest processes)
import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Per-category default period (#425).
@MainActor
final class CategoryPeriodTests: XCTestCase {
    private let key = "period.byCategory"

    override func setUp() { reset() }
    override func tearDown() { reset() }

    /// The pin and the saved filters of a test would be inherited by the next one (#1469).
    private func reset() {
        AppDefaults.store.removeObject(forKey: key)
        AppDefaults.store.removeObject(forKey: AppModel.pinnedCategoryKeysKey)
        AppDefaults.store.removeObject(forKey: AppModel.categorySetsKey)
        AppDefaults.store.removeObject(forKey: AppModel.lastPeriodKey)
        AppDefaults.store.removeObject(forKey: AppModel.subcategoryPeriodsKey)
        AppDefaults.store.removeObject(forKey: AppModel.singlePeriodKey)
        AppDefaults.store.removeObject(forKey: AppModel.openingBalanceKey)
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

    /// The unpinned categories each remember their own period, else cover the whole time (#425); a pinned category
    /// keeps its period with its filters (#1469); the account views keep theirs.
    func testPeriodBelongsToTheFilterSet() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let ids = model.categories.filter { $0.parentId == nil }.map(\.id) // a subcategory would follow its main one
        let (a, b) = (try XCTUnwrap(ids.first), try XCTUnwrap(ids.dropFirst().first))
        let year = Period.menu()[4][0]

        model.sidebarSelection = .allAccounts
        model.interactivePeriod = .months12
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, .all, "no own period yet: the whole time")
        model.choosePeriod(year, for: a) // the sign in the sidebar; the period above the list is for the list alone
        XCTAssertEqual(model.period, year)
        model.sidebarSelection = .category(b)
        XCTAssertEqual(model.period, .all, "another category does not take it over")
        model.toggleCategoryPin()
        model.interactivePeriod = .days(7)
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, year, "back in its own period")
        model.sidebarSelection = .allAccounts
        XCTAssertEqual(model.period, .months12, "the account views keep their own period")
        model.sidebarSelection = .category(b)
        XCTAssertEqual(model.period, .days(7), "the pin keeps the period of its category")
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, year, "the own period outlasts the account view")
        model.sidebarSelection = .category(b)
        model.toggleCategoryPin()
        XCTAssertEqual(model.period, .all, "released: the period of the pin is not the category's own")
    }

    /// A category's own period applies only while it is selected; the other views keep theirs (#425).
    func testCategoryPeriodDoesNotMoveOtherViews() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let ids = model.categories.filter { $0.parentId == nil }.map(\.id) // a subcategory would follow its main one
        let (a, b) = (try XCTUnwrap(ids.first), try XCTUnwrap(ids.dropFirst().first))
        let year = Period.menu()[4][0]

        model.interactivePeriod = .months12
        model.sidebarSelection = .category(a)
        model.choosePeriod(year, for: a) // the sign in the sidebar; the period above the list is for the list alone
        XCTAssertEqual(model.period, year)
        model.sidebarSelection = .allAccounts
        XCTAssertEqual(model.period, .months12)
        // a category without its own period shows the whole time, not the last category's
        model.sidebarSelection = .category(a)
        model.sidebarSelection = .category(b)
        XCTAssertEqual(model.period, .all)
        model.sidebarSelection = .category(a)
        XCTAssertEqual(model.period, year)
    }

    /// Every sidebar sum covers its category's own period, whatever the column shows (#425).
    func testSidebarSumsKeepEachCategorysPeriod() async throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let month = Period.previousMonth()
        let (from, to) = month.range
        let inMonth = try XCTUnwrap(try XCTUnwrap(model.vault).categorySums(from: from, to: to, filter: .unfiltered).first { $0.totalCents != 0 })
        model.setCategoryPeriod(month, for: inMonth.id)

        model.sidebarSelection = .category(inMonth.id)
        XCTAssertEqual(model.period, month)
        model.sidebarSelection = .allAccounts
        XCTAssertEqual(model.period, .all)
        await model.ownPeriodSumsTask?.value
        XCTAssertEqual(model.categoryOwnPeriodSums[inMonth.id]?.cents, inMonth.totalCents)
        // only the category, the ones below it and the main ones above it differ from the general period
        let parents = Dictionary(uniqueKeysWithValues: model.categories.map { ($0.id, $0.parentId) })
        let chain = { (id: Int64) -> Set<Int64> in
            var (out, next) = (Set([id]), parents[id] ?? nil)
            while let p = next { out.insert(p); next = parents[p] ?? nil }
            return out
        }
        XCTAssertEqual(Set(model.categoryOwnPeriodSums.keys),
                       chain(inMonth.id).union(model.categories.map(\.id).filter { chain($0).contains(inMonth.id) }))
    }

    /// The period above the list looks at something for a moment: it does not change the category's sign.
    func testPeriodAboveTheListDoesNotChangeTheCategory() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let a = try XCTUnwrap(model.categories.first { $0.parentId == nil }).id
        model.sidebarSelection = .category(a)
        model.interactivePeriod = .months12
        XCTAssertEqual(model.period, .months12)
        XCTAssertFalse(model.hasOwnPeriod(a))
        XCTAssertEqual(model.sidebarPeriod(of: a), .all)
    }
}
