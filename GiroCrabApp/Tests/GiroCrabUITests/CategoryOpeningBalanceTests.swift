import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// „Mit Anfangsbestand“: income counts the balance before the period, so a category above income and spending
/// shows the balance of the accounts; a depot's value, which changes without bookings, stays out.
// test: serial-defaults
@MainActor
final class CategoryOpeningBalanceTests: XCTestCase {
    /// The small demo saves periods and the opening balance: the next test must not inherit them.
    override func tearDown() {
        for key in ["period.byCategory", AppModel.openingBalanceKey, AppModel.singlePeriodKey, AppModel.subcategoryPeriodsKey] {
            AppDefaults.store.removeObject(forKey: key)
        }
    }

    func testSumOfAllCategoriesIsTheBalanceOfTheAccounts() async throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed", "--demo-small"], environment: [:]))
        let all = try XCTUnwrap(model.categories.first { $0.name == "1.0 Buchungen" })
        let income = try XCTUnwrap(model.categories.first { $0.name == "1.1 Einnahmen" })
        for _ in 0..<100 where model.categoryOwnPeriodSums[income.id]?.opening == nil { try await Task.sleep(for: .milliseconds(50)) }
        let accounts = model.openingBalanceAccounts
        XCTAssertFalse(accounts.contains { $0.kind == .brokerage })
        // pending bookings count in the categories already: the header's „nach Vorgemerktem“
        let pending = model.bookings.filter(\.isPending).reduce(0) { $0 + $1.amountCents }
        XCTAssertEqual(model.categoryOwnPeriodSums[all.id]?.cents, accounts.reduce(0) { $0 + $1.balanceCents } + pending)
        XCTAssertNil(model.categoryOwnPeriodSums[all.id]?.opening, "the calculation belongs to the category with the switch")
    }
}
