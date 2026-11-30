import XCTest
import SwiftUI
@testable import GiroCrabUI

/// Eigenes Design (Einstellungen › Darstellung): starting points, the saved design and the contrast hint.
final class ColorDesignTests: XCTestCase {
    func testStartingPointsKeepTextReadableOnEveryColumn() {
        for design in [DesignColors.light, .dark, .yellow, .green, .orange, .purple,
                       .yellowDark, .greenDark, .orangeDark, .purpleDark,
                       .classic, .sage, .ochre] {
            XCTAssertTrue(design.unreadableBackgrounds.isEmpty)
            // the accent is used for text (links, menus) too
            for bg in design.backgrounds {
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(design.accent, bg.hex), 4.5, "\(design.accent) on \(bg.name)")
            }
        }
    }

    func testOwnDesignRoundTripsAndFallsBack() {
        var own = DesignColors.dark
        own.sidebar = "#123456"
        XCTAssertEqual(DesignColors.custom(from: own.json), own)
        XCTAssertEqual(DesignColors.custom(from: ""), .customDefault)
        XCTAssertEqual(DesignColors.custom(from: "{kaputt"), .customDefault)
    }

    func testUnreadableTextIsNamed() {
        var own = DesignColors.light
        own.inspector = own.text
        XCTAssertEqual(own.unreadableBackgrounds, [String(localized: "Inspektor")])
    }

    func testHellAndDunkelKeepTheSystemColours() {
        XCTAssertNil(AppAppearance.system.colors(customJSON: ""))
        XCTAssertNil(AppAppearance.light.colors(customJSON: DesignColors.dark.json))
        XCTAssertNil(AppAppearance.dark.colors(customJSON: DesignColors.dark.json))
        XCTAssertEqual(AppAppearance.custom.colors(customJSON: DesignColors.dark.json), .dark)
        XCTAssertEqual(AppAppearance.purple.colors(customJSON: DesignColors.dark.json), .purple)
        XCTAssertEqual(AppAppearance.green.colorScheme, .light)
        XCTAssertEqual(AppAppearance.greenDark.colorScheme, .dark)
        XCTAssertEqual(AppAppearance.groups.flatMap { $0 }.count, AppAppearance.allCases.count)
    }

    #if os(macOS)
    func testDesignAccentReplacesTheAppAccentUntilCleared() {
        DesignAccent.set(DesignColors.green.accent)
        defer { DesignAccent.set(nil) }
        XCTAssertEqual(DesignAccent.nsColor.map { Color(nsColor: $0).hexRGB }, DesignColors.green.accent)
        DesignAccent.set(nil)
        XCTAssertNil(DesignAccent.nsColor)
    }
    #endif
}
