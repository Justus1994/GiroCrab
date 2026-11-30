import XCTest
import GiroCrabCore
@testable import GiroCrabUI

/// The Auswertung stays open when a category or account is chosen in the sidebar.
@MainActor
final class AnalysisNavigationTests: XCTestCase {
    func testChoosingACategoryKeepsTheAnalysis() throws {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        model.mainPage = .analysis
        let category = try XCTUnwrap(model.categories.first { $0.parentId == nil })
        model.interactiveSidebarSelection = .category(category.id)
        XCTAssertEqual(model.mainPage, .analysis)
        XCTAssertEqual(model.sidebarSelection, .category(category.id))
        model.interactiveSidebarSelection = .allAccounts
        XCTAssertEqual(model.mainPage, .analysis)
    }
}
