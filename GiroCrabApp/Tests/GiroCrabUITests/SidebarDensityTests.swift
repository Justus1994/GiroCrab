import XCTest
@testable import GiroCrabUI

/// Account rows of the sidebar: spacious (bank below the name) or compact (one line, #884).
final class SidebarDensityTests: XCTestCase {
    func testDefaultDependsOnPlatform() {
        #if os(macOS)
        XCTAssertEqual(SidebarDensity.defaultValue, .compact)
        #else
        XCTAssertEqual(SidebarDensity.defaultValue, .spacious)
        #endif
        XCTAssertEqual(SidebarDensity.defaultsKey, "sidebarDensity")
    }

    func testStoredValuesStayReadable() {
        XCTAssertEqual(SidebarDensity(rawValue: "spacious"), .spacious)
        XCTAssertEqual(SidebarDensity(rawValue: "compact"), .compact)
    }

    func testCompactDropsOnlyThePlainBankLine() {
        XCTAssertTrue(SidebarDensity.spacious.showsSubtitle("Musterbank", bank: "Musterbank"))
        XCTAssertFalse(SidebarDensity.compact.showsSubtitle("Musterbank", bank: "Musterbank"))
        // namesake distinction, owner / IBAN hit while searching: still shown
        XCTAssertTrue(SidebarDensity.compact.showsSubtitle("Musterbank · Erika", bank: "Musterbank"))
        XCTAssertTrue(SidebarDensity.compact.showsSubtitle("Erika Mustermann", bank: "Musterbank"))
        XCTAssertFalse(SidebarDensity.compact.showsSubtitle("", bank: ""))
        // a namesake without owner or number: the bank is all that tells the accounts apart
        XCTAssertTrue(SidebarDensity.compact.showsSubtitle("Musterbank", bank: "Musterbank", hasNamesake: true))
        XCTAssertFalse(SidebarDensity.spacious.showsSubtitle("", bank: "Musterbank"))
    }

    func testCompactHasNoRepaymentOrArchiveLine() {
        XCTAssertTrue(SidebarDensity.spacious.showsStatusLine)
        XCTAssertFalse(SidebarDensity.compact.showsStatusLine)
    }

    func testInitialsOnlyWithSeveralOwners() {
        XCTAssertFalse(SidebarDensity.hasSeveralOwners([]))
        XCTAssertFalse(SidebarDensity.hasSeveralOwners(["Erika Mustermann", "erika mustermann ", ""]))
        XCTAssertTrue(SidebarDensity.hasSeveralOwners(["Erika Mustermann", "Anna Maria Mustermann"]))
    }

    func testOwnerInitials() {
        XCTAssertEqual(SidebarDensity.initials(of: "Erika Mustermann"), "EM")
        XCTAssertEqual(SidebarDensity.initials(of: "anna maria mustermann"), "AM")
        XCTAssertEqual(SidebarDensity.initials(of: "Dr. Erika Mustermann"), "EM")
        XCTAssertEqual(SidebarDensity.initials(of: "Mustermann, Erika"), "EM")
        XCTAssertEqual(SidebarDensity.initials(of: "Erika und Max Mustermann"), "EM")
        XCTAssertEqual(SidebarDensity.initials(of: "Muster GmbH & Co. KG"), "MK")
        XCTAssertEqual(SidebarDensity.initials(of: "Erika"), "E")
        XCTAssertEqual(SidebarDensity.initials(of: ""), "")
        XCTAssertEqual(SidebarDensity.initials(of: "Erika Mustermann, Max Mustermann"), "EM")
        XCTAssertEqual(SidebarDensity.initials(of: "Muster GmbH, Berlin"), "MB")
    }
}


#if os(macOS)
final class SidebarValueColumnsTests: XCTestCase {
    func testWidthRatherThanTextSizeDeterminesRowArrangement() {
        for scale: CGFloat in [1, 1.15, 1.3] {
            XCTAssertTrue(SidebarValueColumns(sidebarWidth: 240 * scale, amountWidth: 95 * scale,
                                              textScale: scale).stacked)
            XCTAssertFalse(SidebarValueColumns(sidebarWidth: 480 * scale, amountWidth: 95 * scale,
                                               textScale: scale).stacked)
        }
    }

    func testWiderAmountsTriggerStackingAtSameWidth() {
        XCTAssertFalse(SidebarValueColumns(sidebarWidth: 300, amountWidth: 80, textScale: 1).stacked)
        XCTAssertTrue(SidebarValueColumns(sidebarWidth: 300, amountWidth: 140, textScale: 1).stacked)
    }
}
#endif

/// Red sums in the sidebar mean money runs short, not that a loan exists.
@MainActor
final class SidebarSumTests: XCTestCase {
    func testOnlyLoansDoNotTurnASumRed() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let loan = try XCTUnwrap(model.allAccounts.first { $0.kind == .loan && $0.balanceCents < 0 })
        XCTAssertFalse(SidebarSum.isShort(100, accounts: [loan]))
        XCTAssertFalse(SidebarSum.isShort(loan.balanceCents, accounts: [loan]))
        XCTAssertFalse(SidebarSum.isShort(loan.balanceCents + 100, accounts: [loan]))
        // something else is below zero, too
        XCTAssertTrue(SidebarSum.isShort(loan.balanceCents - 100, accounts: [loan]))
        XCTAssertTrue(SidebarSum.isShort(-100, accounts: []))
        // a loan in another currency explains nothing
        XCTAssertTrue(SidebarSum.isShort(loan.balanceCents, currency: "USD", accounts: [loan]))
    }
}
