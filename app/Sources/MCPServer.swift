import Foundation

class MCPServer {
    private let socketPath: String
    private let maxConnectAttempts = 10
    private let retryDelay: useconds_t = 500_000 // 0.5s

    init(socketPath: String? = nil) {
        self.socketPath = socketPath ?? SocketServer.defaultSocketPath
    }

    func run() -> Never {
        setbuf(stdout, nil)
        setbuf(stdin, nil)

        let sockFD = connectToSocket()
        let stdinFD: Int32 = STDIN_FILENO
        let stdoutFD: Int32 = STDOUT_FILENO

        // Set both fds to non-blocking
        _ = fcntl(stdinFD, F_SETFL, fcntl(stdinFD, F_GETFL) | O_NONBLOCK)
        _ = fcntl(sockFD, F_SETFL, fcntl(sockFD, F_GETFL) | O_NONBLOCK)

        let bufSize = 8192
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: bufSize)

        var stdinOpen = true

        while true {
            var fds = [
                pollfd(fd: stdinFD, events: stdinOpen ? Int16(POLLIN) : 0, revents: 0),
                pollfd(fd: sockFD, events: Int16(POLLIN), revents: 0)
            ]

            let ready = poll(&fds, 2, -1)
            if ready < 0 { break }

            // stdin → socket
            if fds[0].revents & Int16(POLLIN) != 0 {
                let n = read(stdinFD, buf, bufSize)
                if n <= 0 {
                    stdinOpen = false
                    shutdown(sockFD, SHUT_WR)
                } else {
                    writeAll(fd: sockFD, buf: buf, count: n)
                }
            }
            if fds[0].revents & Int16(POLLHUP | POLLERR) != 0 && stdinOpen {
                stdinOpen = false
                shutdown(sockFD, SHUT_WR)
            }

            // socket → stdout
            if fds[1].revents & Int16(POLLIN) != 0 {
                let n = read(sockFD, buf, bufSize)
                if n <= 0 { break }
                writeAll(fd: stdoutFD, buf: buf, count: n)
            }
            if fds[1].revents & Int16(POLLHUP | POLLERR) != 0 {
                break
            }
        }

        buf.deallocate()
        exit(0)
    }

    private func writeAll(fd: Int32, buf: UnsafePointer<UInt8>, count: Int) {
        var written = 0
        while written < count {
            let w = write(fd, buf + written, count - written)
            if w <= 0 { exit(0) }
            written += w
        }
    }

    private func connectToSocket() -> Int32 {
        if let fd = attemptConnect() {
            return fd
        }

        launchApp()

        for _ in 0..<maxConnectAttempts {
            usleep(retryDelay)
            if let fd = attemptConnect() {
                return fd
            }
        }

        fputs("Failed to connect to ReadTerminalMCP app after launching it.\n", stderr)
        exit(1)
    }

    private func attemptConnect() -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = socketPath.utf8CString
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
            close(fd)
            return nil
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { sunPathPtr in
            sunPathPtr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { dst in
                for i in 0..<pathBytes.count {
                    dst[i] = pathBytes[i]
                }
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                connect(fd, sockaddrPtr, addrLen)
            }
        }
        guard connectResult == 0 else {
            close(fd)
            return nil
        }

        return fd
    }

    private func launchApp() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-b", "com.drewgrenning.ReadTerminalMCP"]
        try? process.run()
    }
}
