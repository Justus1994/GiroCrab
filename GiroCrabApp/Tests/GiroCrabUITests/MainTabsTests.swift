#if os(macOS)
// test: serial-defaults (shares UserDefaults.standard across xctest processes)
import XCTest
@testable import GiroCrabUI

/// The tabs at the top of the window (docs/SYMBOLLEISTE_UI.md).
@MainActor
final class MainTabsTests: XCTestCase {
    private func demo() -> AppModel { AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:])) }

    func testEveryTabOpensItsPage() {
        let model = demo()
        for tab in TopTab.allCases {
            model.open(tab)
            XCTAssertEqual(TopTab(page: model.mainPage, scope: model.scope), tab)
        }
        model.open(.bookings)
    }

    func testTabLeadsBackFromAnotherPageOfTheSidebar() async {
        let model = demo()
        model.sidebarSelection = .planned
        model.open(.bookings)
        await model.selectionLoadTask?.value
        XCTAssertEqual(model.mainColumn, .bookings)
        XCTAssertEqual(model.mainPage, .list)
    }

    /// The tabs' middle is the window's middle, with and without a sidebar, whatever stands behind them.
    func testTabsStandInTheMiddleOfTheWindow() {
        for (sidebar, control) in [(326.0, 70.0), (326, 1), (0, 70), (240, 300)] {
            let (window, tabs) = (1800.0, 490.0)
            let p = ToolbarCentering.padding(sidebar: sidebar, window: window, tabs: tabs, control: control)
            let width = tabs + control + abs(p)
            let start = sidebar + (window - sidebar - width) / 2 + max(-p, 0)
            XCTAssertEqual(start + tabs / 2, window / 2, accuracy: 0.01)
        }
        // narrow: no empty space that would push a button out
        XCTAssertEqual(ToolbarCentering.padding(sidebar: 326, window: 1000, tabs: 490, control: 70), 0)
    }
}
#endif
