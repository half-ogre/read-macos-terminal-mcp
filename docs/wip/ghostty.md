# Ghostty Support — Blocked

## Summary

Ghostty support via the macOS Accessibility API is not viable for reading terminal content. Only the active tab's content is accessible — inactive tabs cannot be read without switching to them, which is disruptive to the user. This is a fundamental limitation of Ghostty's AX API, not something we can work around.

## What was built

A Unix socket server architecture to solve the AX permission problem:

- **Problem**: macOS grants Accessibility permissions per-application identity. When Claude Code spawns the MCP binary via `--stdio`, the subprocess doesn't inherit the GUI app's permissions.
- **Solution**: The GUI app (which has AX permission) runs a Unix socket server. The `--stdio` binary is a thin proxy that forwards JSON-RPC over the socket.

### Files added/modified

- `app/Sources/ToolHandler.swift` — Extracted tool dispatch logic from MCPServer into shared class
- `app/Sources/SocketServer.swift` — Unix socket server at `~/Library/Application Support/ReadTerminalMCP/mcp.sock`, also installs CLI binary
- `app/Sources/MCPServer.swift` — Rewritten as a single-threaded `poll(2)` stdio-to-socket proxy
- `app/Sources/GhosttyBackend.swift` — Updated to enumerate tabs via AXTabGroup
- `app/Sources/Accessibility.swift` — Added `getSubrole`, `tabNotActive` error
- `app/Sources/App.swift` — Starts socket server and installs CLI binary on launch
- `app/Sources/PermissionManager.swift` — Added MCP config path validation
- `app/Sources/MenuBarView.swift` — Updated status display and install path

### Hard-won lessons

1. **Code signing**: A binary copied from a signed `.app` bundle retains the bundle's code signature. Running it standalone causes macOS to hang trying to validate the bundle context. Fix: ad-hoc re-sign (`codesign --force --sign -`) after copying.
2. **Launch Services**: Running a binary named `ReadTerminalMCP` from inside a directory named `ReadTerminalMCP` confuses macOS Launch Services when the `.app` is also running. The CLI binary was renamed to `read-terminal-mcp`.
3. **FileHandle threading**: `FileHandle.availableData` is not safe for concurrent read/write from different threads on the same handle. Replaced with raw POSIX `poll(2)` + `read(2)` / `write(2)`.

## Why Ghostty is blocked

Ghostty's AX tree structure for a window with tabs:

```
AXWindow
├── AXGroup (AXHostingView)
│   └── AXGroup ("Terminal pane")
│       └── AXTextArea  ← only ONE, for the active tab
├── AXTabGroup ("Tab bar, N tabs")
│   ├── AXRadioButton (AXTabButton) — tab 1, value="0"
│   ├── AXRadioButton (AXTabButton) — tab 2, value="1" (active)
│   └── ...
└── (window chrome buttons)
```

- There is only **one AXTextArea** per window, corresponding to the currently active tab.
- Inactive tabs have no accessible text content.
- The only way to read an inactive tab is to programmatically click its AXRadioButton to switch to it, read the content, then switch back. This is visible to the user and unacceptable for a read-only tool.
- This is a Ghostty limitation — there is no API or AX attribute to read background tab content.

## Possible paths forward

1. **Ghostty feature request**: Ask Ghostty to expose background tab content via AX API (e.g., an AXTextArea per tab, or a custom AX attribute). This is the only clean solution.
2. **Ghostty CLI/IPC**: If Ghostty adds a CLI or IPC mechanism to query tab content, that would bypass the AX limitation entirely.
3. **Accept active-tab-only**: Ship with the limitation that only the active Ghostty tab is readable. The socket server architecture works correctly for this case.
