# Contributing to TK Terminal Grid

For a bug report, include your macOS version, Mac architecture, Swift version, steps to reproduce, and expected and actual behavior. Use a disposable folder. Remove private paths, credentials, session IDs, and terminal history before sharing logs or images. Avoid posting sensitive security details in a public issue.

For changes, keep the scope focused and explain how you verified the behavior. Preserve input isolation and the CLI's authentication and approval settings.

## Check a change

```sh
bash build.sh
swift test --disable-automatic-resolution
codesign --verify --strict "build/TK Terminal Grid.app"
open "build/TK Terminal Grid.app"
```

Automated tests cover simulated AppKit drops, unusual paths, missing commands, mock CLI launches, and right-click paste with private pasteboards. They require no agent accounts.

## Manual checks

1. In each pane, run `cd "$(mktemp -d)" && pwd && echo $$ && stty size`. Check that the folders and process IDs differ.
2. Drop a disposable folder with spaces and Unicode in its name. Cancel first, then repeat and choose Terminal. Verify `pwd` and repeat with ⌘O.
3. Drag a divider and check `stty size` in both neighboring panes. Maximize and restore one pane. Its shell PID should stay the same.
4. Copy harmless text and right-click the other pane. Check that only that pane received text and nothing was submitted. Cancel a multiline paste.
5. Open ten panes. Verify distinct colors, a single active marker, and that ⌘T cannot add an eleventh. Cancel a close, then close a pane and reuse its slot.
6. In a disposable pane run `sleep 180`. Cancel quit, then confirm quit. Verify the test shell and foreground job exited.

Keep local handoff files and generated builds out of pull requests.
