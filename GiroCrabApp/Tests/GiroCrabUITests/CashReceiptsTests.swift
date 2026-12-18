import XCTest
@testable import GiroCrabUI

/// Kassenzettel mit Bargeld verrechnen: total, date and shop from a receipt's text.
final class CashReceiptsTests: XCTestCase {
    func testReadsTheTotalLineTheDateAndTheShop() {
        let text = """
        REWE Markt GmbH
        Musterstraße 1
        BANANEN           1,29
        VOLLMILCH         1,15
        BROT              2,49
        SUMME EUR         4,93
        Geg. BAR         10,00
        Rückgeld          5,07
        27.11.26 18:04
        """
        let parsed = CashReceipts.parse(text)
        XCTAssertEqual(parsed?.totalCents, 493, "the SUMME line, not the larger cash given")
        XCTAssertEqual(parsed?.date, "2026-11-27")
        XCTAssertEqual(parsed?.merchant, "REWE Markt GmbH")
    }

    func testWithoutATotalLineTheLargestAmountCounts() {
        let parsed = CashReceipts.parse("Bäckerei Sonnenschein\n2 Brötchen 0,80\nKuchen 3,00\n1.234,50 Gutschein?")
        XCTAssertEqual(parsed?.totalCents, 123_450)
        XCTAssertNil(parsed?.date)
    }

    func testNoAmountNoBooking() {
        XCTAssertNil(CashReceipts.parse("Vielen Dank für Ihren Einkauf"))
    }
}
