import AppKit
import SwiftTerm

final class GridTerminalView: LocalProcessTerminalView {
    static let defaultPointSize: CGFloat = 14

    // Keep the whole gesture together, even if Option changes during the click.
    private var forwardingRightClick = false
    var rightClickPasteboard: NSPasteboard = .general

    override func rightMouseDown(with event: NSEvent) {
        forwardingRightClick = event.modifierFlags.contains(.option)
        if forwardingRightClick {
            super.rightMouseDown(with: event)
            return
        }
        pasteFromRightClick(rightClickPasteboard)
    }

    override func rightMouseDragged(with event: NSEvent) {
        if forwardingRightClick { super.rightMouseDragged(with: event) }
    }

    override func rightMouseUp(with event: NSEvent) {
        if forwardingRightClick { super.rightMouseUp(with: event) }
        forwardingRightClick = false
    }

    private func pasteFromRightClick(_ board: NSPasteboard) {
        guard process?.running == true, let window, window.makeFirstResponder(self),
              let text = board.string(forType: .string), !text.isEmpty else { return }

        // Use the exact snapshot the user confirmed, even if the clipboard
        // changes while the alert is open. Never display or log its contents.
        if Self.requiresConfirmation(text) {
            let alert = NSAlert()
            alert.messageText = "Paste this text into the terminal?"
            alert.informativeText = "It contains line breaks or control characters that could run commands immediately."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Paste")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        guard process?.running == true, window.firstResponder === self else { return }
        pasteText(text)
    }

    static func requiresConfirmation(_ text: String) -> Bool {
        text.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) != nil
    }
}
