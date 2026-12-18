import SwiftUI
import XCTest
@testable import GiroCrabUI

/// Secondary texts and symbols of a booking row on the solid selection colour (#2594).
final class RowTextTests: XCTestCase {
    private func resolved(_ style: RowText, selected: Bool) -> Color {
        var environment = EnvironmentValues()
        environment.onSelectedBookingRow = selected
        return style.resolve(in: environment)
    }

    func testSelectedRowTurnsEveryRowTextWhite() {
        for style in [RowText.secondary, RowText.tertiary] {
            XCTAssertEqual(resolved(style, selected: true), RowText.selectedSecondary)
        }
        XCTAssertEqual(resolved(RowText.text, selected: true), .white)
    }

    func testOtherRowsKeepTheThemeColours() {
        // dynamic colours are not Equatable: compare what they resolve to, in light and dark
        for scheme in [ColorScheme.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            for (style, spec) in [(RowText.secondary, Theme.secondarySpec), (.tertiary, Theme.tertiarySpec), (.text, Theme.textSpec)] {
                let shown = resolved(style, selected: false).resolve(in: environment)
                let expected = spec.color.resolve(in: environment)
                XCTAssertEqual(shown.red, expected.red, accuracy: 0.001)
                XCTAssertEqual(shown.green, expected.green, accuracy: 0.001)
                XCTAssertEqual(shown.blue, expected.blue, accuracy: 0.001)
            }
        }
    }

    /// The soft selection keeps the row's own colours: they must reach AA on every accent, light and dark.
    func testRowTextReachesAAOnTheSelection() {
        for accent in DesignAccent.allCases {
            let fill = accent.selection
            for spec in [Theme.textSpec, Theme.secondarySpec] {
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(spec.light, fill.light), 4.5, "\(accent) light")
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(spec.dark, fill.dark), 4.5, "\(accent) dark")
            }
        }
    }
}
