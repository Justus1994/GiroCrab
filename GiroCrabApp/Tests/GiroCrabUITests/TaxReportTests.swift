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

    func testEveryAreaHasAFormAndAHint() {
        for area in TaxArea.allCases {
            XCTAssertFalse(area.hint.isEmpty, "\(area)")
            XCTAssertFalse(area.form.title.isEmpty)
        }
        XCTAssertTrue(TaxArea.capital.isIncome)
        XCTAssertFalse(TaxArea.craftsmen.isIncome)
    }

    /// No automatic sorting into tax posts (#2291): without the user's own choice nothing is assigned,
    /// even when a category name sounds like a post; a saved choice keeps only existing categories.
    func testOnlyTheUsersOwnAssignmentCounts() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let cats = model.categories
        XCTAssertFalse(cats.isEmpty)
        XCTAssertTrue(TaxReport.areas(saved: "", categories: cats).isEmpty)
        let picked = cats[0].id
        let saved = TaxReport.encode([.craftsmen: [picked, -42]])
        XCTAssertEqual(TaxReport.areas(saved: saved, categories: cats)[.craftsmen], [picked])
    }
}
