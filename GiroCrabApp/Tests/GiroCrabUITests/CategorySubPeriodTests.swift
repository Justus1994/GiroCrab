// test: serial-defaults (shares UserDefaults.standard across xctest processes)
import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// „Zeiträume der Unterkategorien“ (#425): a main category sums every subcategory in its own period.
@MainActor
final class CategorySubPeriodTests: XCTestCase {
    private let keys = ["period.byCategory", AppModel.subcategoryPeriodsKey, AppModel.singlePeriodKey, AppModel.lastPeriodKey,
                        AppModel.openingBalanceKey]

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
        let inMonth = Dictionary(uniqueKeysWithValues: try vault.categorySums(from: from, to: to, filter: .unfiltered).map { ($0.id, $0.totalCents) })
        let sub = try XCTUnwrap(all.first { c in
            c.parentId != nil && inMonth[c.id] != 0 && inMonth[c.id] != c.totalCents
        })
        let main = try XCTUnwrap(all.first { $0.id == sub.parentId })

        model.setCategoryPeriod(month, for: sub.id)
        // no switch needed: another period below it is enough
        XCTAssertEqual(model.categoryPeriodTags[main.id], .different)
        XCTAssertEqual(model.categoryPeriodTags[sub.id], .period(month))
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
        XCTAssertEqual(model.categoryPeriodTags[main.id], .period(.all))
        model.setUsesSubcategoryPeriods(true, for: main.id)
        XCTAssertEqual(model.categoryPeriodTags[main.id], .different)
    }

    /// The sidebar's period window: sets, removes and evens out periods without opening the category.
    func testChoosingAPeriodInTheSidebar() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let sub = try XCTUnwrap(model.categories.first { $0.parentId != nil })
        let main = try XCTUnwrap(sub.parentId)
        let (year, month) = (Period.menu()[4][0], Period.previousMonth())
        model.sidebarSelection = .allAccounts

        model.choosePeriod(year, for: main)
        XCTAssertEqual(model.sidebarPeriod(of: sub.id), year)
        XCTAssertEqual(model.period, .all, "the open list keeps its period")
        model.choosePeriod(month, for: sub.id)
        XCTAssertEqual(model.categoryPeriodTags[main], .different)
        // one period for everything below: the subcategory's own one waits until the switch is off again
        model.setForcesPeriodOnSubcategories(true, for: main)
        XCTAssertEqual(model.categoryPeriodTags[main], .period(year))
        XCTAssertEqual(model.sidebarPeriod(of: sub.id), year)
        XCTAssertTrue(model.hasOwnPeriod(sub.id))
        model.setForcesPeriodOnSubcategories(false, for: main)
        XCTAssertEqual(model.sidebarPeriod(of: sub.id), month)
        // choosing a period while „V“ is shown turns the switch on by itself
        model.choosePeriod(year, for: main)
        XCTAssertTrue(model.forcesPeriodOnSubcategories(main))
        model.setForcesPeriodOnSubcategories(false, for: main)
        model.choosePeriod(nil, for: sub.id)

        // the open category follows at once
        model.sidebarSelection = .category(sub.id)
        XCTAssertEqual(model.period, year)
        model.choosePeriod(month, for: sub.id)
        XCTAssertEqual(model.period, month)
        model.choosePeriod(nil, for: sub.id)
        XCTAssertEqual(model.period, year)
        model.choosePeriod(nil, for: main)
        XCTAssertEqual(model.period, .all)
    }

    /// A main category's period counts for what is below it, so one sign is enough.
    func testSubcategoriesFollowTheirMainCategory() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let sub = try XCTUnwrap(model.categories.first { $0.parentId != nil })
        let main = try XCTUnwrap(sub.parentId)
        let year = Period.menu()[4][0]
        XCTAssertEqual(model.categoryPeriodTags[sub.id], .period(.all))
        model.setCategoryPeriod(year, for: main)
        XCTAssertEqual(model.categoryPeriodTags[main], .period(year))
        XCTAssertEqual(model.categoryPeriodTags[sub.id], .period(year))
        XCTAssertEqual(model.ownCategoryPeriod(for: .category(sub.id)), year)
        // the same period set by hand is no difference
        model.setCategoryPeriod(year, for: sub.id)
        XCTAssertEqual(model.categoryPeriodTags[main], .period(year))
        XCTAssertEqual(CategoryPeriodTag.period(.all).letter, String(localized: "G"))
        XCTAssertEqual(CategoryPeriodTag.period(Period.menu()[4][0]).letter, String(localized: "J"))
    }

    func testOpeningBalanceIsOfferedForIncomeOnly() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let mains = model.categories.filter { $0.parentId == nil }
        let income = try XCTUnwrap(mains.first { model.offersOpeningBalance($0) })
        XCTAssertTrue(mains.contains { !model.offersOpeningBalance($0) })
        XCTAssertFalse(model.countsOpeningBalance(income.id))
        model.setCountsOpeningBalance(true, for: income.id)
        XCTAssertTrue(model.countsOpeningBalance(income.id))
        model.setCountsOpeningBalance(false, for: income.id)
        XCTAssertFalse(model.countsOpeningBalance(income.id))
    }
}
