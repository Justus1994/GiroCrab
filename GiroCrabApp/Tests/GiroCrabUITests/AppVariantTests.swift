import XCTest
@testable import GiroCrabUI

/// A test copy next to the official app (bundle id ending in `.test`) keeps its own vault folder and
/// keychain items; the release apps keep their folder and keychain names exactly as before.
final class AppVariantTests: XCTestCase {
    func testReleaseBundlesKeepTheirFolderAndKeychainNames() {
        for id in ["de.girocrab.app", "app.girocrab.mac", nil] {
            let test = AppVariant.isTest(bundleID: id)
            XCTAssertFalse(test, "\(id ?? "swift run") is no test copy")
            XCTAssertEqual(AppVariant.folderName(isTest: test), "GiroCrab")
            XCTAssertEqual(AppVariant.keychainService("de.girocrab.vault", suffix: AppVariant.suffix(bundleID: id)), "de.girocrab.vault")
        }
    }

    func testTestCopyUsesItsOwnFolderAndKeychainItems() {
        let test = AppVariant.isTest(bundleID: "app.girocrab.mac.test")
        XCTAssertTrue(test)
        XCTAssertEqual(AppVariant.folderName(isTest: test), "GiroCrab Test")
        XCTAssertEqual(AppVariant.keychainService("de.girocrab.vault", suffix: "test"), "de.girocrab.vault.test")
        XCTAssertFalse(AppVariant.isTest(bundleID: "app.girocrab.mac.testing"), "only the exact suffix counts")
    }

    func testSecondTestCopySharesNothingWithTheOthers() {
        let suffix = AppVariant.suffix(bundleID: "app.girocrab.mac.test2")
        XCTAssertEqual(suffix, "test2")
        XCTAssertTrue(AppVariant.isTest(bundleID: "app.girocrab.mac.test2"))
        XCTAssertEqual(AppVariant.folderName(suffix: suffix), "GiroCrab Test 2")
        XCTAssertEqual(AppVariant.keychainService("de.girocrab.vault", suffix: suffix), "de.girocrab.vault.test2")
    }

    func testTheRunningTestsAreNoTestCopy() {
        XCTAssertEqual(AppVariant.folderName, "GiroCrab")
        XCTAssertEqual(AppVariant.keychainService("de.girocrab.vault"), "de.girocrab.vault")
        XCTAssertEqual(ICloudFolderMigration.folderName, "GiroCrab", "the official iCloud Drive folder stays")
    }

    @MainActor
    func testStatementFolderSuggestionStaysOutOfTheOfficialSyncFolder() {
        let docs = URL(fileURLWithPath: "/iCloud", isDirectory: true)
        XCTAssertEqual(AppModel.mirrorURL(in: docs, isTest: false).path, "/iCloud/GiroCrab/Kontoauszüge")
        XCTAssertEqual(AppModel.mirrorURL(in: docs, isTest: true).path, "/iCloud/GiroCrab Test/Kontoauszüge")
    }
}
