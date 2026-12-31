import AppKit
import SwiftTerm

final class GridWindow: NSWindow {
    var focusChanged: (() -> Void)?

    // Handle the shifted and unshifted plus key before SwiftTerm sees it.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if firstResponder is GridTerminalView, event.type == .keyDown {
            switch (modifiers, event.charactersIgnoringModifiers) {
            case (.command, "="), (.command, "+"), ([.command, .shift], "+"):
                increaseTerminalFont()
            case (.command, "-"):
                decreaseTerminalFont()
            case (.command, "0"):
                resetTerminalFont()
            default:
                return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc func increaseTerminalFont() { resizeText(by: 1) }
    @objc func decreaseTerminalFont() { resizeText(by: -1) }
    @objc func resetTerminalFont() { resizeText(by: 0) }

    private func resizeText(by delta: CGFloat) {
        guard let terminal = firstResponder as? GridTerminalView else { return }
        let current = terminal.font.pointSize
        let size = delta == 0 ? GridTerminalView.defaultPointSize : min(36, max(8, current + delta))
        if size != current {
            terminal.font = .monospacedSystemFont(ofSize: size, weight: .regular)
        }
    }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        if accepted { focusChanged?() }
        return accepted
    }
}

final class Pane: NSView, LocalProcessTerminalViewDelegate {
    // A pane keeps its number through moves and reflows. Leave SwiftTerm's ANSI
    // colors alone so command output retains its original meaning.
    private static let accents: [Int] = [
        0x44E0C4, 0xFFB357, 0xB497FF, 0x83D96B, 0xFF8093,
        0x6EB3FF, 0xF6DA54, 0xF28DE0, 0x57D5FF, 0xFF9466
    ]
    private let accent: NSColor
    private let shade: NSColor
    private static let ink = NSColor(srgbRed: 0.045, green: 0.055, blue: 0.07, alpha: 1)

    let terminal = GridTerminalView(frame: NSRect(x: 0, y: 0, width: 480, height: 400))
    let header = NSTextField(labelWithString: "")
    private let expand = NSButton()
    private let close = NSButton()
    var onExpand: ((Pane) -> Void)?
    var onClose: ((Pane) -> Void)?
    var closing = false { didSet { close.isEnabled = !closing; refresh() } }
    let number: Int
    let launch: FolderLaunch?
    var status: String?
    var finished: (() -> Void)?

    init(_ number: Int, launch: FolderLaunch?) {
        self.launch = launch
        self.number = number
        let rgb = Self.accents[(number - 1) % Self.accents.count]
        func channel(_ shift: Int) -> CGFloat { CGFloat((rgb >> shift) & 255) / 255 }
        let color = NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: 1)
        accent = color
        shade = color.blended(withFraction: 0.84, of: Self.ink) ?? Self.ink
        super.init(frame: NSRect(x: 0, y: 0, width: 500, height: 460))
        wantsLayer = true
        layer?.cornerRadius = 10
        header.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        terminal.font = .monospacedSystemFont(ofSize: GridTerminalView.defaultPointSize, weight: .regular)
        terminal.processDelegate = self
        for button in [expand, close] {
            button.isBordered = false
            button.imagePosition = .imageOnly
            button.target = self
            button.refusesFirstResponder = true
            addSubview(button)
        }
        expand.action = #selector(toggleSize)
        showRestore(false)
        close.action = #selector(closePane)
        close.toolTip = "Close terminal \(number)"
        close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: close.toolTip)
        close.setAccessibilityLabel(close.toolTip)
        if let launch {
            header.toolTip = "\(launch.choice.rawValue) · \(launch.folder.path)"
        }
        header.lineBreakMode = .byTruncatingTail
        addSubview(header)
        addSubview(terminal)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func toggleSize() { onExpand?(self) }
    @objc private func closePane() { onClose?(self) }

    func showRestore(_ restore: Bool) {
        expand.toolTip = restore ? "Restore grid" : "Maximize terminal \(number)"
        expand.setAccessibilityLabel(expand.toolTip)
        let icon = restore ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
        expand.image = NSImage(systemSymbolName: icon, accessibilityDescription: expand.toolTip)
    }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: 12, y: bounds.height - 31, width: bounds.width - 78, height: 19)
        expand.frame = NSRect(x: bounds.width - 63, y: bounds.height - 35, width: 28, height: 28)
        close.frame = NSRect(x: bounds.width - 35, y: bounds.height - 35, width: 28, height: 28)
        terminal.frame = NSRect(x: 8, y: 8, width: bounds.width - 16, height: bounds.height - 50)
    }

    func refresh() {
        let focused = window?.firstResponder === terminal && window?.isKeyWindow == true
        let foreground = focused ? Self.ink : accent
        layer?.backgroundColor = (focused ? accent : shade).cgColor
        layer?.borderColor = accent.cgColor
        layer?.borderWidth = focused ? 3 : 1.5
        header.textColor = foreground
        expand.contentTintColor = foreground
        close.contentTintColor = foreground
        let detail = status ?? (closing ? "Stopping…" : (focused ? "● ACTIVE" : ""))
        let name = launch?.choice.command ?? "zsh"
        let project = launch.map { "  ·  " + $0.folder.lastPathComponent } ?? ""
        let marker = detail.isEmpty ? "" : " " + detail
        header.stringValue = String(format: "%02d", number) + marker + " " + name + project
    }

    func start() {
        // Finder does not inherit a terminal's PATH. Let zsh load the user's
        // login and interactive startup files, including any version managers.
        terminal.startProcess(executable: "/bin/zsh", args: launch?.arguments ?? ["-l", "-i"],
                              currentDirectory: NSHomeDirectory())
    }

    func stop() {
        guard status == nil, let process = terminal.process, process.running else { return }
        // Signal only this PTY's foreground group and its own shell.
        let pid = process.shellPid
        let group = tcgetpgrp(process.childfd)
        if group > 1 && group != pid && group != getpgrp() {
            kill(-group, SIGHUP)
        }
        if pid > 1 && process.shellPid == pid { kill(pid, SIGHUP) }
        process.terminate()
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        status = exitCode.map { "Exited  \($0)" } ?? "Stopped"
        refresh()
        finished?()
    }

    func processFailedToStart(source: TerminalView, error: LocalProcessError) {
        status = "Could not start zsh"
        refresh()
        finished?()
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
}

final class GridApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let grid = TerminalGrid(frame: .zero)
    private var panes: [Pane] { grid.panes }
    private let countLabel = NSTextField(labelWithString: "")
    private let newButton = NSButton(title: "New Terminal", target: nil, action: nil)
    private let folderButton = NSButton(title: "Drop a folder or click to open…", target: nil, action: nil)
    private let folderItem = NSMenuItem(title: "Open Folder…", action: #selector(pickFolder), keyEquivalent: "o")
    private let newItem = NSMenuItem(title: "New Terminal", action: #selector(addPane), keyEquivalent: "t")
    let window = GridWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 620),
                            styleMask: [.titled, .closable, .resizable, .miniaturizable],
                            backing: .buffered, defer: false)
    var stopping = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        menu.addItem(withTitle: "Grid", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Quit TK Terminal Grid", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = NSMenu(title: "File")
        menu.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        file.autoenablesItems = false
        newItem.target = self
        file.addItem(newItem)
        folderItem.target = self
        file.addItem(folderItem)
        let edit = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let view = NSMenu(title: "View")
        menu.addItem(withTitle: "View", action: nil, keyEquivalent: "").submenu = view
        view.addItem(withTitle: "Increase Font Size", action: #selector(GridWindow.increaseTerminalFont), keyEquivalent: "+")
        view.addItem(withTitle: "Decrease Font Size", action: #selector(GridWindow.decreaseTerminalFont), keyEquivalent: "-")
        view.addItem(withTitle: "Reset Font Size", action: #selector(GridWindow.resetTerminalFont), keyEquivalent: "0")
        NSApp.mainMenu = menu
        window.title = "TK Terminal Grid"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 860, height: 480)
        let root = FolderWorkspace(frame: window.contentView!.bounds)
        window.contentView = root
        root.onDrop = { [weak self] url in self?.chooseTerminal(for: url) }
        root.onHover = { [weak self] hovering in
            guard let self else { return }
            self.folderButton.bezelColor = hovering ? .systemMint : nil
            self.folderButton.title = hovering ? "Release to choose a terminal" : "Drop a folder or click to open…"
        }
        folderButton.target = self
        folderButton.action = #selector(pickFolder)
        folderButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        folderButton.imagePosition = .imageLeading
        folderButton.bezelStyle = .rounded
        folderButton.refusesFirstResponder = true
        folderButton.toolTip = "Open a folder in a new pane (⌘O)"
        folderButton.frame = NSRect(x: root.bounds.width - 282, y: root.bounds.height - 41, width: 276, height: 34)
        folderButton.autoresizingMask = [.minXMargin, .minYMargin]
        root.addSubview(folderButton)
        grid.frame = NSRect(x: 10, y: 10, width: root.bounds.width - 20, height: root.bounds.height - 58)
        grid.autoresizingMask = [.width, .height]
        root.addSubview(grid)

        newButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        newButton.imagePosition = .imageLeading
        newButton.bezelStyle = .rounded
        newButton.bezelColor = .systemMint
        newButton.target = self
        newButton.action = #selector(addPane)
        newButton.refusesFirstResponder = true
        newButton.frame = NSRect(x: 6, y: root.bounds.height - 41, width: 148, height: 34)
        newButton.autoresizingMask = [.minYMargin]
        root.addSubview(newButton)
        countLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        countLabel.textColor = .secondaryLabelColor
        countLabel.frame = NSRect(x: 162, y: root.bounds.height - 33, width: 380, height: 19)
        countLabel.autoresizingMask = [.minYMargin]
        root.addSubview(countLabel)

        window.focusChanged = { [weak self] in self?.refresh() }
        window.center()
        window.makeKeyAndOrderFront(nil)
        addPane()
        addPane()
        focus(panes.first)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func focus(_ pane: Pane?) {
        _ = window.makeFirstResponder(pane?.terminal)
        refresh()
    }

    private func updateControls() {
        let full = panes.count >= TerminalGrid.limit
        newButton.isEnabled = !full && !stopping
        newItem.isEnabled = newButton.isEnabled
        folderItem.isEnabled = newButton.isEnabled
        folderButton.isEnabled = newButton.isEnabled
        newButton.toolTip = full ? "Close a terminal to make room" : "New Terminal (⌘T)"
        let hint = full ? "Close a terminal to add another" : "⌘T"
        countLabel.stringValue = "\(panes.count) / \(TerminalGrid.limit) terminals     ·     \(hint)"
    }

    @objc private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Folder"
        let github = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/GitHub")
        if FolderLaunch.isDirectory(github) { panel.directoryURL = github }
        if panel.runModal() == .OK, let url = panel.url { chooseTerminal(for: url) }
    }

    private func report(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }

    private func chooseTerminal(for folder: URL) {
        guard !stopping else { return }
        guard panes.count < TerminalGrid.limit else {
            report("Close a terminal to make room for this folder.")
            return
        }
        let alert = NSAlert()
        alert.messageText = "Open \(folder.lastPathComponent) in a new pane?"
        alert.informativeText = folder.path
        alert.icon = NSWorkspace.shared.icon(forFile: folder.path)
        let options = TerminalChoice.allCases
        for choice in options { alert.addButton(withTitle: choice.rawValue) }
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        // Do not start an agent on an accidental Return.
        alert.buttons.first?.keyEquivalent = ""
        let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        guard options.indices.contains(index) else { return }
        guard FolderLaunch.isDirectory(folder) else {
            report("This folder is no longer available. Check the path and folder permissions.")
            return
        }
        createPane(launch: FolderLaunch(folder: folder, choice: options[index]))
    }

    @objc private func addPane() { createPane(launch: nil) }

    private func createPane(launch: FolderLaunch?) {
        guard !stopping, let number = (1...TerminalGrid.limit).first(where: { id in
            !panes.contains { $0.number == id }
        }) else { return }
        let pane = Pane(number, launch: launch)
        pane.onExpand = { [weak self] selected in
            self?.grid.toggleSize(of: selected)
            self?.focus(selected)
        }
        pane.onClose = { [weak self] selected in self?.closePane(selected) }
        pane.finished = { [weak self, weak pane] in
            guard let self, let pane else { return }
            if self.stopping { self.checkShutdown() }
            else if pane.closing { self.removePane(pane) }
        }
        grid.append(pane)
        updateControls()
        focus(pane)
        pane.start()
    }

    private func closePane(_ pane: Pane) {
        guard !stopping, !pane.closing else { return }
        if pane.status != nil {
            removePane(pane)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Close terminal \(pane.number)?"
        alert.informativeText = "This stops its shell and running commands. Other terminals will stay open."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Stop and Close")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        if pane.status != nil {
            removePane(pane)
            return
        }
        pane.closing = true
        pane.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak pane] in
            guard let pane, pane.status == nil else { return }
            pane.closing = false
            pane.header.stringValue = "Still running — exit manually"
        }
    }

    private func removePane(_ pane: Pane) {
        guard let index = panes.firstIndex(of: pane) else { return }
        let active = panes.first { window.firstResponder === $0.terminal && $0 !== pane }
        grid.remove(pane)
        updateControls()
        focus(active ?? panes.dropFirst(index).first ?? panes.last)
    }

    func refresh() { panes.forEach { $0.refresh() } }
    func windowDidBecomeKey(_ notification: Notification) { refresh() }
    func windowDidResignKey(_ notification: Notification) { refresh() }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    func checkShutdown() {
        if stopping && panes.allSatisfy({ $0.status != nil }) {
            stopping = false
            NSApp.reply(toApplicationShouldTerminate: true)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard panes.contains(where: { $0.status == nil }) else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Stop live shells and quit?"
        alert.informativeText = "Running commands may lose unsaved work."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Stop and Quit")
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        stopping = true
        updateControls()
        DispatchQueue.main.async {
            self.panes.forEach { $0.stop() }
            self.checkShutdown()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if self.stopping {
                self.stopping = false
                self.updateControls()
                NSApp.reply(toApplicationShouldTerminate: false)
                self.window.title = "Shell still running — exit it manually before quitting"
            }
        }
        return .terminateLater
    }
}

let application = NSApplication.shared
application.setActivationPolicy(.regular)
application.appearance = NSAppearance(named: .darkAqua)
let delegate = GridApp()
application.delegate = delegate
application.run()
