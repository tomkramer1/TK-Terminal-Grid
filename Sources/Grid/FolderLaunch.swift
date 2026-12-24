import AppKit

enum TerminalChoice: String, CaseIterable {
    case claude = "Claude Code"
    case codex = "Codex CLI"
    case shell = "Terminal"

    var command: String {
        switch self {
        case .claude: return "claude"
        case .codex: return "codex"
        case .shell: return "zsh"
        }
    }
}

struct FolderLaunch {
    let folder: URL
    let choice: TerminalChoice

    static func isDirectory(_ url: URL) -> Bool {
        guard url.isFileURL, (url.host ?? "").isEmpty || url.host == "localhost" else { return false }
        var directory: ObjCBool = false
        let manager = FileManager.default
        return manager.fileExists(atPath: url.path, isDirectory: &directory)
            && directory.boolValue && manager.isExecutableFile(atPath: url.path)
    }

    // Paths are positional arguments, never shell source or pasted input.
    // Check cd explicitly since the PTY implementation ignores chdir failure.
    var arguments: [String] {
        if choice == .shell {
            return ["-f", "-c", Self.shellScript, "grid", folder.path]
        }
        return ["-l", "-i", "-c", Self.agentScript, "grid", choice.command, folder.path]
    }

    private static let shellScript = #"""
    builtin cd -q -- "$1" || exit 1
    exec /bin/zsh -l -i
    """#

    // Resolve an external executable using the login PATH at home. Ignore
    // relative search entries such as ./bin before entering the project.
    private static let agentScript = #"""
    emulate -L zsh
    typeset -a grid_dirs
    for grid_dir in "${path[@]}"; do
        [[ "$grid_dir" == /* ]] && grid_dirs+=("$grid_dir")
    done
    path=("${grid_dirs[@]}")
    grid_exe=$(builtin whence -p -- "$1")
    if [[ "$grid_exe" != /* || ! -f "$grid_exe" || ! -x "$grid_exe" ]]; then
        print -u2 -r -- "Cannot find $1 on your login PATH."
        print -u2 -r -- "Open Terminal and check: command -v $1"
        print -u2 -r -- "Install it or update your login PATH, then reopen this folder."
        exit 127
    fi
    builtin cd -q -- "$2" || exit 1
    exec "$grid_exe"
    """#
}

final class FolderWorkspace: NSView {
    var onDrop: ((URL) -> Void)?
    var onHover: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    static func singleFolder(from pasteboard: NSPasteboard) -> URL? {
        guard pasteboard.pasteboardItems?.count == 1,
              let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                  options: [.urlReadingFileURLsOnly: true]) as? [URL],
              let url = urls.first, FolderLaunch.isDirectory(url) else { return nil }
        return url
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSourceOperationMask.contains(.copy),
              Self.singleFolder(from: sender.draggingPasteboard) != nil else { return [] }
        onHover?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onHover?(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { onHover?(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onHover?(false)
        guard let url = Self.singleFolder(from: sender.draggingPasteboard) else { return false }
        DispatchQueue.main.async { [weak self] in self?.onDrop?(url) }
        return true
    }
}
