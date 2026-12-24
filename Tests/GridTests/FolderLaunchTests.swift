import AppKit
import XCTest
@testable import Grid

final class FolderLaunchTests: XCTestCase {
    private var home: URL!
    private var repo: URL!
    private var bin: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        repo = home.appendingPathComponent("A repo '温' $(touch GOTCHA); &", isDirectory: true)
        bin = home.appendingPathComponent("test bin", isDirectory: true)
        for url in [repo!, bin!] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: home)
    }

    private func runChoice(_ choice: TerminalChoice) throws -> (Int32, String) {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/zsh")
        task.currentDirectoryURL = home
        task.environment = ["HOME": home.path, "ZDOTDIR": home.path, "PATH": ".:" + bin.path,
                            "LANG": "en_US.UTF-8", "TERM": "xterm-256color"]
        task.arguments = FolderLaunch(folder: repo, choice: choice).arguments
        // Never load a developer's PATH or invoke real CLIs in tests.
        if choice != .shell { task.arguments?.insert("-f", at: 0) }
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = output
        task.standardError = output
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return (task.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    private func fakeCLI(_ name: String, in directory: URL) throws {
        let file = directory.appendingPathComponent(name)
        try "#!/bin/sh\nprintf 'mock:%s:%s:%s\\n' \"$0\" \"$PWD\" \"$#\"\n".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    }

    func testBothAgentsReceiveExactDirectoryAndNoOptions() throws {
        for choice in [TerminalChoice.claude, .codex] {
            try fakeCLI(choice.command, in: bin)
            let (status, output) = try runChoice(choice)
            XCTAssertEqual(status, 0, output)
            XCTAssertTrue(output.contains("mock:\(bin.path)/\(choice.command):\(repo.path):0"), output)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent("GOTCHA").path))
    }

    func testMissingCommandIgnoresRelativeExecutables() throws {
        try fakeCLI("claude", in: home)
        try fakeCLI("claude", in: repo)
        let (status, output) = try runChoice(.claude)
        XCTAssertEqual(status, 127, output)
        XCTAssertTrue(output.contains("command -v claude"), output)
        XCTAssertFalse(output.contains("mock:"))
    }

    func testMissingDirectoryFailsClosed() throws {
        try fakeCLI("codex", in: bin)
        try FileManager.default.removeItem(at: repo)
        let (status, output) = try runChoice(.codex)
        XCTAssertNotEqual(status, 0)
        XCTAssertFalse(output.contains("mock:"))
    }

    func testShellStartupDirectory() throws {
        try "print -r -- \"shell:$PWD\"\nexit 0\n".write(to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        let (status, output) = try runChoice(.shell)
        XCTAssertEqual(status, 0, output)
        XCTAssertTrue(output.contains("shell:\(repo.path)"), output)
    }

    @MainActor func testFinderPasteboardOnlyAcceptsOneFolder() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.writeObjects([repo as NSURL])
        XCTAssertEqual(FolderWorkspace.singleFolder(from: board)?.path, repo.path)
        board.clearContents()
        board.writeObjects([repo as NSURL, bin as NSURL])
        XCTAssertNil(FolderWorkspace.singleFolder(from: board))
        board.clearContents()
        try fakeCLI("file", in: bin)
        board.writeObjects([bin.appendingPathComponent("file") as NSURL])
        XCTAssertNil(FolderWorkspace.singleFolder(from: board))
    }
    @MainActor func testFolderDropOffersChoiceOnlyAfterRelease() async {
        let target = FolderWorkspace(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        let drag = TestDrag()
        defer { drag.draggingPasteboard.releaseGlobally() }
        drag.draggingPasteboard.writeObjects([repo as NSURL])
        var received = [URL]()
        var hovering = false
        target.onHover = { hovering = $0 }
        target.onDrop = { received.append($0) }
        XCTAssertTrue(target.registeredDraggedTypes.contains(.fileURL))
        XCTAssertEqual(target.draggingEntered(drag), .copy)
        XCTAssertTrue(hovering)
        target.draggingExited(drag)
        XCTAssertFalse(hovering)
        XCTAssertTrue(received.isEmpty)
        XCTAssertEqual(target.draggingEntered(drag), .copy)
        XCTAssertTrue(target.prepareForDragOperation(drag))
        XCTAssertTrue(target.performDragOperation(drag))
        target.draggingEnded(drag)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        XCTAssertFalse(hovering)
        XCTAssertEqual(received.map { $0.path }, [repo.path])
    }
}

private final class TestDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingSourceOperationMask: NSDragOperation = [.copy, .move]
    let draggingLocation = NSPoint.zero
    let draggedImageLocation = NSPoint.zero
    let draggingSequenceNumber = 1
    var draggingDestinationWindow: NSWindow? { nil }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight = .none
    func resetSpringLoading() {}
    func slideDraggedImage(to screenPoint: NSPoint) {}
    override func namesOfPromisedFilesDropped(atDestination dropDestination: URL) -> [String]? { nil }
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?,
                                classes classArray: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
