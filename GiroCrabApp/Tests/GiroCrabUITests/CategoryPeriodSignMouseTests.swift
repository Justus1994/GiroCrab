#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import GiroCrabUI

/// The period signs (M, J, G, V) at the right end of the category rows answer to the mouse: the drop zones
/// for dragging categories lie on top of the rows and must leave them free.
// test: serial-defaults
@MainActor
final class CategoryPeriodSignMouseTests: XCTestCase {
    private func makeSidebar() async throws -> (AppModel, NSWindow, NSTableView) {
        let model = AppModel(options: LaunchOptions(arguments: ["--demo-seed"], environment: [:]))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 1400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SidebarView().environment(model).frame(width: 320, height: 1400))
        window.orderFrontRegardless()
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(50))
            window.layoutIfNeeded()
            if !model.categoryPeriodTags.isEmpty, let t = table(in: window.contentView), t.numberOfRows > 20 { break }
        }
        return (model, window, try XCTUnwrap(table(in: window.contentView)))
    }

    private func table(in view: NSView?) -> NSTableView? {
        guard let view else { return nil }
        if let t = view as? NSTableView { return t }
        for v in view.subviews { if let t = table(in: v) { return t } }
        return nil
    }

    private func event(_ type: NSEvent.EventType, at p: NSPoint, in window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    /// The middle of the sign in each row, in window coordinates.
    private func signs(_ table: NSTableView) -> [NSPoint] {
        (0..<table.numberOfRows).map { row in
            let cell = table.frameOfCell(atColumn: 0, row: row)
            return table.convert(NSPoint(x: cell.maxX - 16, y: cell.midY), to: nil)
        }
    }

    func testClickOnTheSignOpensItsWindow() async throws {
        let (model, window, table) = try await makeSidebar()
        defer { window.close() }
        var opened: Set<Int64> = []
        for p in signs(table) {
            model.periodPickerCategory = nil
            NSApp.postEvent(event(.leftMouseUp, at: p, in: window), atStart: false)
            window.sendEvent(event(.leftMouseDown, at: p, in: window))
            if let up = NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .default, dequeue: true) { window.sendEvent(up) }
            try await Task.sleep(for: .milliseconds(20))
            if let id = model.periodPickerCategory { opened.insert(id) }
        }
        model.periodPickerCategory = nil
        XCTAssertGreaterThan(opened.count, 5)
    }
}
#endif
