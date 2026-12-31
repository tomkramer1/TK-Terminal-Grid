import AppKit
import XCTest
@testable import Grid

final class FontSizeTests: XCTestCase {
    @MainActor func testShortcutsResizeOnlyTheFocusedPane() async throws {
        _ = NSApplication.shared
        let frame = NSRect(x: 0, y: 0, width: 1000, height: 360)
        let window = GridWindow(contentRect: frame, styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let left = Pane(1, launch: nil)
        let right = Pane(2, launch: nil)
        for pane in [left, right] {
            window.contentView?.addSubview(pane)
            pane.layoutSubtreeIfNeeded()
        }
        func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
                keyCode: key == "-" ? 27 : key == "0" ? 29 : 24))
            XCTAssertTrue(window.performKeyEquivalent(with: event))
        }
        XCTAssertTrue(window.makeFirstResponder(left.terminal))
        let initial = left.terminal.terminalDimensions
        XCTAssertEqual(left.terminal.font.pointSize, 14)
        try press("+", [.command, .shift])
        try press("=")
        try press("+")
        XCTAssertEqual(left.terminal.font.pointSize, 17)
        XCTAssertLessThan(left.terminal.terminalDimensions.cols, initial.cols)
        XCTAssertEqual(right.terminal.font.pointSize, 14)
        XCTAssertTrue(window.makeFirstResponder(right.terminal))
        try press("-")
        XCTAssertEqual(right.terminal.font.pointSize, 13)
        XCTAssertEqual(left.terminal.font.pointSize, 17)
        for _ in 0..<10 { try press("-") }
        XCTAssertEqual(right.terminal.font.pointSize, 8)
        for _ in 0..<30 { try press("=") }
        XCTAssertEqual(right.terminal.font.pointSize, 36)
        try press("0")
        XCTAssertEqual(right.terminal.font.pointSize, 14)
        XCTAssertEqual(left.terminal.font.pointSize, 17)
    }
}
