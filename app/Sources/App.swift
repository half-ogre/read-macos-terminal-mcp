import SwiftUI

struct ReadTerminalApp: App {
    @StateObject private var permissionManager = PermissionManager()

    private let socketServer: SocketServer

    init() {
        SocketServer.installCLI()
        let toolHandler = ToolHandler()
        let server = SocketServer(toolHandler: toolHandler)
        self.socketServer = server
        server.start()
    }

    private var menuBarIcon: String {
        switch permissionManager.installStatus {
        case .success:
            return "checkmark.circle.fill"
        case .failed:
            return "xmark.circle.fill"
        case .none:
            return permissionManager.isReady ? "terminal.fill" : "exclamationmark.triangle.fill"
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(permissionManager: permissionManager)
        } label: {
            Image(systemName: menuBarIcon)
        }

        Window("Read macOS Terminal MCP Setup", id: "setup") {
            SetupView(permissionManager: permissionManager)
        }
        .defaultSize(width: 480, height: 400)
    }
}
