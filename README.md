<p align="center"><img src="Assets/AppIcon.png" alt="" width="112"></p>

# TK Terminal Grid

Run up to ten independent terminals in one native macOS window. Drag a project folder from Finder, choose **Claude Code**, **Codex CLI**, or **Terminal**, and start working in that folder.

![Four color-coded terminal panes showing sample Git, test, and dev server output](Assets/GridPreview.png)

*Preview with illustrative output. The bright header marks the pane receiving keyboard input.*

## Build and run

You'll need **macOS 14 or later**, Git, and Xcode with **Swift 6.2**. Tested on Apple Silicon with Xcode 26.3. The first build downloads the dependencies pinned in [Package.resolved](Package.resolved).

```sh
git clone https://github.com/tomkramer1/TK-Terminal-Grid.git
cd TK-Terminal-Grid
bash build.sh
open "build/TK Terminal Grid.app"
```

The script creates a locally signed debug app. You can open it from Finder in the `build` folder. This is a source preview without a notarized installer. No agent or API key is required for a plain shell.

## Open your first project

1. Drag one folder onto the window, or press **⌘O**. The picker starts in `~/Documents/GitHub` if that directory exists. Any accessible local folder or Git worktree works.
2. Check the path and choose a tool. Cancel leaves your current panes alone.
3. Look for **● ACTIVE** on the new pane. Hover over its header for the original launch path.

Claude Code and Codex CLI are optional and installed separately. Grid launches the selected executable without extra arguments. Your CLI handles sign-in, approval prompts, network access, and any account charges.

## Controls

| Action | How |
| --- | --- |
| Start another zsh session | **⌘T** or **+ New Terminal** |
| Open a project | Drop a folder or press **⌘O** |
| Focus a pane | Click inside the terminal |
| Increase or decrease text in the focused pane | **⌘+** (or **⌘=**) / **⌘−** in one-point steps from 8 to 36 pt |
| Reset the focused pane to 14 pt | **⌘0** |
| Resize | Drag the gap between panes or rows |
| Maximize or restore | Click the diagonal arrows in a pane header |
| Copy or paste | **⌘C** / **⌘V** |
| Paste into a specific pane | Right-click inside it. Grid asks before pasting line breaks or control characters. |
| Send a right-click to the running program | **Option** + right-click |
| Close a pane | Click **×** and confirm if the shell is running |
| Quit | **⌘Q** and confirm stopping live sessions |

Grid starts with two shells. Each pane has its own pseudoterminal, scrollback, and color. Adding or removing a pane balances the rows again. At ten panes, close one to make room. Typing `exit` keeps the output visible until you close that pane.

## Local behavior and limitations

- Grid has no telemetry, cloud backend, or transcript storage. Shells and tools can still save their own history and configuration.
- Commands run with your Mac user permissions. Panes have separate processes but share the filesystem. Use separate Git worktrees when two agents might edit the same files.
- Quitting stops the attached shells. Detached jobs may survive. Grid does not restore sessions or adopt existing Terminal windows.
- The current build is macOS only. Possible next steps include named panes, drag-to-reorder, and saving layout preferences without automatically restarting agents.

## Troubleshooting

**CLI not found?** Run `command -v claude` or `command -v codex` in a new pane. The launcher reads your zsh login environment and looks for executable files in absolute PATH entries. Shell aliases and functions are skipped. After updating your PATH, reopen the folder.

**Wrong Swift version?** Check `swift --version` and `xcode-select -p`. Select an Xcode toolchain that provides Swift 6.2 or newer.

## Development and license

Built by TK Softworks with Swift, AppKit, and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm). See [CONTRIBUTING.md](CONTRIBUTING.md) for tests and bug reports.

Released under the [MIT License](LICENSE). Dependencies retain their [own licenses and notices](THIRD_PARTY_NOTICES.md).
