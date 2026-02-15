import AppKit
import Combine

enum InstallStatus: Equatable {
    case none
    case success
    case failed(String)
}

class PermissionManager: ObservableObject {
    @Published var accessibilityGranted = false
    @Published var automationGranted = false
    @Published var mcpConfigCorrect = false
    @Published var installStatus: InstallStatus = .none

    var allPermissionsGranted: Bool {
        accessibilityGranted && automationGranted
    }

    var isReady: Bool {
        allPermissionsGranted && mcpConfigCorrect
    }

    private var timer: Timer?
    private var installResetTimer: Timer?

    func setInstallStatus(_ status: InstallStatus) {
        installStatus = status
        installResetTimer?.invalidate()
        if status != .none {
            installResetTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: false) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.installStatus = .none
                }
            }
        }
    }

    init() {
        accessibilityGranted = checkAccessibilityPermission()
        automationGranted = checkAutomationPermission()
        mcpConfigCorrect = checkMCPConfig()
        startPolling()
    }

    deinit {
        timer?.invalidate()
    }

    private func startPolling() {
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            DispatchQueue.main.async {
                self.accessibilityGranted = checkAccessibilityPermission()
                self.automationGranted = checkAutomationPermission()
                self.mcpConfigCorrect = self.checkMCPConfig()
            }
        }
    }

    func requestAccessibility() {
        _ = checkAccessibilityPermission(prompt: true)
    }

    func requestAutomation() {
        // Trigger the automation prompt by trying to script Terminal.app
        _ = checkAutomationPermission()
        // Also open System Settings to the right pane
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }

    private func checkMCPConfig() -> Bool {
        let configURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: configURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let servers = json["mcpServers"] as? [String: Any],
              let entry = servers["read-macos-terminal-mcp"] as? [String: Any],
              let command = entry["command"] as? String else {
            return false
        }
        return command == SocketServer.cliBinaryPath
    }
}
