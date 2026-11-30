import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Inspector "Künftige Buchungen … immer so einordnen": a plain merchant rule, made and removed.
@MainActor
final class AlwaysCategorizeTests: XCTestCase {
    func testToggleMakesAndRemovesTheMerchantRule() async throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        XCTAssertEqual(model.vaultState, .open)
        let bookings = try XCTUnwrap(model.vault).listTransactions(filter: model.currentFilter).transactions
        // a categorised booking of a payee without a merchant rule yet
        model.ensureRulesLoaded()
        let booking = try XCTUnwrap(bookings.first {
            $0.categoryId != nil && !model.newRuleDraft(from: $0).pattern.isEmpty && model.merchantRule(for: $0) == nil
        })

        await model.setAlwaysCategorize(true, for: booking)
        let rule = try XCTUnwrap(model.merchantRule(for: booking), "switching on makes a merchant rule")
        XCTAssertEqual(rule.categoryId, booking.categoryId)
        XCTAssertTrue(rule.enabled)
        XCTAssertEqual(model.rules.filter { $0.id == rule.id }.count, 1)

        await model.setAlwaysCategorize(true, for: booking)
        XCTAssertEqual(model.rules.filter { model.merchantRule(for: booking)?.id == $0.id }.count, 1, "no second rule")

        await model.setAlwaysCategorize(false, for: booking)
        XCTAssertNil(model.merchantRule(for: booking), "switching off removes it again")
    }

    func testChangingACategoryAsksWhetherToAlwaysDoSo() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        model.ensureRulesLoaded()
        let booking = try XCTUnwrap(model.bookings.first {
            !model.newRuleDraft(from: $0).pattern.isEmpty && model.merchantRule(for: $0) == nil
        })
        let other = try XCTUnwrap(model.categories.first { $0.depth > 0 && $0.id != booking.categoryId })
        model.setCategory(other.id, for: [booking])
        let prompt = try XCTUnwrap(model.categoryRulePrompt, "a single booking by hand: ask")
        XCTAssertEqual(prompt.categoryID, other.id)
        XCTAssertEqual(prompt.booking.id, booking.id)
        // several bookings at once: no question
        model.categoryRulePrompt = nil
        model.setCategory(other.id, for: Array(model.bookings.prefix(2)))
        XCTAssertNil(model.categoryRulePrompt)
    }
}
