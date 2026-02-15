import AppKit
import Foundation

class SocketServer {
    private let toolHandler: ToolHandler
    private let socketPath: String
    private var serverFD: Int32 = -1
    private let acceptQueue = DispatchQueue(label: "mcp.socket.accept", qos: .userInitiated)

    static var appSupportDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ReadTerminalMCP")
    }

    static var defaultSocketPath: String {
        appSupportDir.appendingPathComponent("mcp.sock").path
    }

    static var cliBinaryPath: String {
        appSupportDir.appendingPathComponent("bin/read-terminal-mcp").path
    }

    /// Copies the current binary to the CLI install path so --stdio processes
    /// run outside the .app bundle and don't confuse Launch Services.
    static func installCLI() {
        guard let execPath = Bundle.main.executablePath else { return }

        let binDir = appSupportDir.appendingPathComponent("bin")
        try? FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

        let dest = URL(fileURLWithPath: cliBinaryPath)
        let source = URL(fileURLWithPath: execPath)

        // Always overwrite to stay in sync after app updates
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: source, to: dest)

        // Ensure executable
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cliBinaryPath)

        // Re-sign ad-hoc so the binary runs outside the .app bundle context.
        // The bundle's "Apple Development" signature causes hangs when
        // macOS tries to validate the bundle for a standalone binary.
        let codesign = Process()
        codesign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        codesign.arguments = ["--force", "--sign", "-", cliBinaryPath]
        try? codesign.run()
        codesign.waitUntilExit()
    }

    init(toolHandler: ToolHandler, socketPath: String? = nil) {
        self.toolHandler = toolHandler
        self.socketPath = socketPath ?? Self.defaultSocketPath
    }

    func start() {
        let dir = (socketPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // Remove stale socket file
        unlink(socketPath)

        serverFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard serverFD >= 0 else {
            fputs("SocketServer: failed to create socket: \(errno)\n", stderr)
            return
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = socketPath.utf8CString
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            fputs("SocketServer: socket path too long\n", stderr)
            close(serverFD)
            serverFD = -1
            return
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { sunPathPtr in
            sunPathPtr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { dst in
                for i in 0..<pathBytes.count {
                    dst[i] = pathBytes[i]
                }
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                bind(serverFD, sockaddrPtr, addrLen)
            }
        }
        guard bindResult == 0 else {
            fputs("SocketServer: bind failed: \(errno)\n", stderr)
            close(serverFD)
            serverFD = -1
            return
        }

        guard listen(serverFD, 5) == 0 else {
            fputs("SocketServer: listen failed: \(errno)\n", stderr)
            close(serverFD)
            serverFD = -1
            return
        }

        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { [socketPath] _ in
            unlink(socketPath)
        }

        acceptQueue.async { [weak self] in
            self?.acceptLoop()
        }
    }

    private func acceptLoop() {
        while serverFD >= 0 {
            let clientFD = accept(serverFD, nil, nil)
            guard clientFD >= 0 else { break }

            DispatchQueue(label: "mcp.socket.client.\(clientFD)", qos: .userInitiated).async { [weak self] in
                self?.handleClient(fd: clientFD)
            }
        }
    }

    private func handleClient(fd: Int32) {
        let fileHandle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var buffer = Data()

        while true {
            let chunk = fileHandle.availableData
            if chunk.isEmpty { break }

            buffer.append(chunk)

            while let newlineRange = buffer.range(of: Data([0x0A])) {
                let lineData = buffer.subdata(in: buffer.startIndex..<newlineRange.lowerBound)
                buffer.removeSubrange(buffer.startIndex...newlineRange.lowerBound)

                guard let line = String(data: lineData, encoding: .utf8), !line.isEmpty else { continue }
                guard let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let method = json["method"] as? String else { continue }

                // Notifications have no id — don't respond
                guard let id = json["id"] else { continue }

                let params = json["params"] as? [String: Any] ?? [:]

                // Dispatch on main thread for AppleScript/AX API access
                let response: [String: Any] = DispatchQueue.main.sync {
                    return self.toolHandler.dispatch(method: method, id: id, params: params)
                }

                guard let responseData = try? JSONSerialization.data(withJSONObject: response),
                      var responseStr = String(data: responseData, encoding: .utf8) else { continue }

                responseStr.append("\n")
                if let data = responseStr.data(using: .utf8) {
                    fileHandle.write(data)
                }
            }
        }
    }

    func stop() {
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
        unlink(socketPath)
    }
}
