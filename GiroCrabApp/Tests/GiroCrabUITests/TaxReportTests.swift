import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// Steuer-Jahresübersicht (docs/STEUER_UI.md): single assignments win over the category.
@MainActor
final class TaxReportTests: XCTestCase {
    func testSingleAssignmentsRoundTripAndWinOverTheCategory() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let rows = Array(model.bookings.prefix(3))
        XCTAssertEqual(rows.count, 3)
        let singles: [Int64: TaxArea] = [rows[0].id: .craftsmen, rows[2].id: .workTools]
        XCTAssertEqual(TaxReport.singles(TaxReport.encodeSingles(singles)), singles)
        XCTAssertTrue(TaxReport.singles("kaputt").isEmpty)

        // rows[0] comes by category into Arbeitsmittel but is put into Handwerker by hand
        let merged = TaxReport.merge(byCategory: [.workTools: [rows[0], rows[1]]], singles: singles, singled: [rows[0], rows[2]])
        XCTAssertEqual(Set(merged[.workTools]?.map(\.id) ?? []), [rows[1].id, rows[2].id])
        XCTAssertEqual(merged[.craftsmen]?.map(\.id), [rows[0].id])
    }

    func testEveryAreaHasAFormAndAnExplanation() {
        for area in TaxArea.allCases {
            XCTAssertFalse(area.explanation.isEmpty, "\(area)")
            XCTAssertFalse(area.form.title.isEmpty)
        }
        XCTAssertTrue(TaxArea.capital.isIncome)
        XCTAssertFalse(TaxArea.craftsmen.isIncome)
    }
}
