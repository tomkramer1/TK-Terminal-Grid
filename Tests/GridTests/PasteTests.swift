import AppKit
import XCTest
@testable import Grid

final class PasteTests: XCTestCase {
    @MainActor func testConfirmationPolicy() {
        XCTAssertFalse(GridTerminalView.requiresConfirmation("hello Ω 🌍"))
        for text in ["one\ntwo", "trailing\n", "return\r", "\u{1B}[201~", "a\tb"] {
            XCTAssertTrue(GridTerminalView.requiresConfirmation(text))
        }
    }

    @MainActor func testRightClickTargetsOnlyClickedPTYWithoutReturn() async throws {
        _ = NSApplication.shared
        let frame = NSRect(x: 0, y: 0, width: 510, height: 260)
        let window = NSWindow(contentRect: frame, styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let board = NSPasteboard.withUniqueName()
        let left = GridTerminalView(frame: frame)
        let right = GridTerminalView(frame: frame)
        defer {
            left.terminate()
            right.terminate()
            window.close()
            board.releaseGlobally()
        }
        for terminal in [left, right] {
            terminal.rightClickPasteboard = board
            window.contentView?.addSubview(terminal)
            terminal.startProcess(executable: "/bin/zsh",
                args: ["-f", "-c", "print READY; read -r line; print SUBMITTED"])
        }
        func output(_ view: GridTerminalView) -> String {
            String(decoding: view.getBufferAsData(), as: UTF8.self)
        }
        for _ in 0..<100 {
            if output(left).contains("READY") && output(right).contains("READY") { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(output(left).contains("READY") && output(right).contains("READY"))
        XCTAssertTrue(window.makeFirstResponder(left))
        let text = "test paste Ω"
        board.setString(text, forType: .string)
        let event = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: .zero,
            modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1))
        right.rightMouseDown(with: event)
        for _ in 0..<100 {
            if output(right).contains(text) { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(window.firstResponder === right)
        XCTAssertFalse(output(left).contains(text))
        XCTAssertEqual(output(right).components(separatedBy: text).count, 2, output(right))
        XCTAssertFalse(output(right).contains("SUBMITTED"))
        XCTAssertTrue(right.process.running)
    }
}
