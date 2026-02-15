import SwiftUI

struct MenuBarView: View {
    @ObservedObject var permissionManager: PermissionManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack {
            switch permissionManager.installStatus {
            case .success:
                Label("Installed in Claude Code", systemImage: "checkmark.circle.fill")
            case .failed(let message):
                Label("Install failed: \(message)", systemImage: "xmark.circle.fill")
            case .none:
                if permissionManager.isReady {
                    Label("Ready", systemImage: "checkmark.circle.fill")
                } else if permissionManager.allPermissionsGranted {
                    Label("Install in Claude Code needed", systemImage: "exclamationmark.triangle.fill")
                } else {
                    Label("Permissions needed", systemImage: "exclamationmark.triangle.fill")
                }
            }

            Divider()

            Button("Set Up Permissions...") {
                openWindow(id: "setup")
                NSApp.activate(ignoringOtherApps: true)
            }

            Button("Install in Claude Code") {
                installInClaudeCode()
            }

            Button("Open Log File") {
                let logFile = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Logs/ReadTerminalMCP.log")
                NSWorkspace.shared.open(logFile)
            }

            Divider()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private func installInClaudeCode() {
        let execPath = SocketServer.cliBinaryPath

        guard FileManager.default.fileExists(atPath: execPath) else {
            log("Failed: CLI binary not installed at \(execPath)")
            permissionManager.setInstallStatus(.failed("CLI binary not found. Restart the app."))
            return
        }

        let claudePath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin/claude").path

        log("Using claude at: \(claudePath)")
        log("Using exec path: \(execPath)")

        // Remove any existing entry first (ignore errors)
        runClaude(claudePath, arguments: ["mcp", "remove", "-s", "user", "read-macos-terminal-mcp"])

        // Add at user scope
        let (exitCode, _, stderr) = runClaude(claudePath, arguments: [
            "mcp", "add",
            "-s", "user",
            "read-macos-terminal-mcp",
            "--",
            execPath, "--stdio"
        ])

        if exitCode == 0 {
            permissionManager.setInstallStatus(.success)
        } else {
            let message = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            permissionManager.setInstallStatus(.failed(message.isEmpty ? "Exit code \(exitCode)" : message))
        }
    }

    @discardableResult
    private func runClaude(_ claudePath: String, arguments: [String]) -> (Int32, String, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: claudePath)
        process.arguments = arguments
        // Ensure we can run even if launched from within a Claude Code session
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "CLAUDECODE")
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            process.waitUntilExit()

            let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

            log("claude \(arguments.joined(separator: " ")) → exit \(process.terminationStatus)")
            if !stdout.isEmpty { log("stdout: \(stdout)") }
            if !stderr.isEmpty { log("stderr: \(stderr)") }

            return (process.terminationStatus, stdout, stderr)
        } catch {
            log("Error running claude: \(error)")
            return (1, "", error.localizedDescription)
        }
    }

    private func log(_ message: String) {
        let logDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs")
        let logFile = logDir.appendingPathComponent("ReadTerminalMCP.log")
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        if let handle = try? FileHandle(forWritingTo: logFile) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        } else {
            try? line.data(using: .utf8)?.write(to: logFile)
        }
    }
}
