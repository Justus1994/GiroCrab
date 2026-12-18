import XCTest
@testable import GiroCrabUI

/// Aussehen: six accents on graphite, and what earlier versions' designs become.
final class ColorDesignTests: XCTestCase {
    func testEveryAccentIsReadable() {
        let s = Theme.surfaces(.neutral)
        for a in DesignAccent.allCases {
            for (fill, on) in [(a.fill, a.onFill), (a.signal, a.onSignal)] {
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(on.light, fill.light), 4.5, "\(a) light")
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(on.dark, fill.dark), 4.5, "\(a) dark")
            }
            for shade in [s.row, s.sidebar, s.inspectorBackground] {
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(a.line.light, shade.light), 4.5, "\(a) line light")
                XCTAssertGreaterThanOrEqual(ReadableColor.contrast(a.line.dark, shade.dark), 4.5, "\(a) line dark")
            }
            XCTAssertNotEqual(a.signal, a.fill, "\(a): the signal stands out from the accent")
        }
    }

    private func migrated(_ values: [String: String]) throws -> (String?, String?) {
        let d = try XCTUnwrap(UserDefaults(suiteName: testDefaultsSuite("design")))
        values.forEach { d.set($1, forKey: $0) }
        DesignMigration.run(d)
        let first = (d.string(forKey: AppAppearance.defaultsKey), d.string(forKey: DesignAccent.key))
        DesignMigration.run(d)
        XCTAssertEqual(first.0, d.string(forKey: AppAppearance.defaultsKey), "a second run changes nothing")
        XCTAssertEqual(first.1, d.string(forKey: DesignAccent.key))
        return first
    }

    func testEarlierDesignsAreCarriedOver() throws {
        let own = try migrated(["appearance": "composed", "appearance.tone": "dark", "appearance.accent": "purple"])
        XCTAssertEqual(own.0, "dark"); XCTAssertEqual(own.1, "purple")
        let sage = try migrated(["appearance": "sage"])
        XCTAssertEqual(sage.0, "light"); XCTAssertEqual(sage.1, "forest")
        let orange = try migrated(["appearance": "orangeDark"])
        XCTAssertEqual(orange.0, "dark"); XCTAssertEqual(orange.1, "orange")
        let custom = try migrated(["appearance": "custom", "appearance.custom": "{\"dark\":true}"])
        XCTAssertEqual(custom.0, "dark"); XCTAssertNil(custom.1)
        let plain = try migrated(["appearance": "light"])
        XCTAssertEqual(plain.0, "light"); XCTAssertNil(plain.1)
    }

    #if os(macOS)
    func testSettingsSearchLeadsToTheRightArea() {
        XCTAssertEqual(SettingsHit.search("schrift").first?.tab, .appearance)
        XCTAssertEqual(SettingsHit.search("MCP").first?.tab, .externalAccess)
        XCTAssertEqual(SettingsHit.search("privat beträge").first?.tab, .security)
        XCTAssertTrue(SettingsHit.search("  ").isEmpty)
        XCTAssertTrue(SettingsHit.search("xyzzy").isEmpty)
        XCTAssertEqual(Set(SettingsHit.all.map(\.id)).count, SettingsHit.all.count)
        XCTAssertTrue(SettingsHit.all.allSatisfy { SettingsTab.areas.contains($0.tab.area) })
    }
    #endif
}
