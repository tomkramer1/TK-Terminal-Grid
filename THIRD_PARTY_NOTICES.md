# Third-party notices

The MIT license in this repository covers TK Terminal Grid. Swift Package Manager fetches dependencies separately. [Package.resolved](Package.resolved) records the exact versions and revisions.

| Package | License | Use |
| --- | --- | --- |
| [SwiftTerm v1.99.6](https://github.com/migueldeicaza/SwiftTerm/blob/2ac12e98beadedc67cd56e622285a38f369075b8/LICENSE) | MIT | Terminal emulation and local PTY sessions |
| [swift-argument-parser 1.8.2](https://github.com/apple/swift-argument-parser/blob/6a52f3251125d74daf04fcbd5e6f08a75d074382/LICENSE.txt) | Apache-2.0 | Resolved by SwiftPM |
| [swift-png 4.5.3](https://github.com/tayloraswift/swift-png/blob/f4a0a2149fe46789dfea35794911dee7b086aff2/LICENSE) | Apache-2.0 | Resolved by SwiftPM |
| [h 1.0.1](https://github.com/rarestype/h/blob/aa3626829160917d4378330617971977cbd78f5b/LICENSE) | Apache-2.0 | Resolved by SwiftPM |

The build script copies the available license and notice files to the app's `Contents/Resources` directory. Claude Code and Codex CLI are separate products and are not bundled with Grid.
