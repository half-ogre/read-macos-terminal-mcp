import Foundation

class ToolHandler {
    func dispatch(method: String, id: Any, params: [String: Any]) -> [String: Any] {
        switch method {
        case "initialize":
            return jsonrpcResult(id: id, result: [
                "protocolVersion": "2024-11-05",
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "read-macos-terminal-mcp", "version": "1.0.0"]
            ])
        case "tools/list":
            return handleToolsList(id: id)
        case "tools/call":
            return handleToolCall(id: id, params: params)
        case "ping":
            return jsonrpcResult(id: id, result: [String: Any]())
        default:
            return jsonrpcError(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - Tool definitions

    private func handleToolsList(id: Any) -> [String: Any] {
        return jsonrpcResult(id: id, result: [
            "tools": [
                [
                    "name": "list_windows",
                    "description": "List all terminal windows across Terminal.app and Ghostty. Auto-detects running terminals.",
                    "inputSchema": [
                        "type": "object",
                        "properties": [
                            "filter": [
                                "type": "string",
                                "description": "Filter windows by name or process (case-insensitive substring match)"
                            ] as [String: Any]
                        ] as [String: Any]
                    ] as [String: Any]
                ] as [String: Any],
                [
                    "name": "get_contents",
                    "description": "Get the text content of a terminal tab or pane. Pass a handle from list_windows.",
                    "inputSchema": [
                        "type": "object",
                        "properties": [
                            "handle": [
                                "type": "string",
                                "description": "The handle from list_windows identifying the tab or pane"
                            ] as [String: Any],
                            "limit": [
                                "type": "integer",
                                "description": "Number of lines to return from the end (defaults to 100, use 0 for all)"
                            ] as [String: Any]
                        ] as [String: Any],
                        "required": ["handle"]
                    ] as [String: Any]
                ] as [String: Any]
            ]
        ])
    }

    // MARK: - Tool dispatch

    private func handleToolCall(id: Any, params: [String: Any]) -> [String: Any] {
        let name = params["name"] as? String ?? ""
        let arguments = params["arguments"] as? [String: Any] ?? [:]

        switch name {
        case "list_windows":
            return handleListWindows(id: id, arguments: arguments)
        case "get_contents":
            return handleGetContents(id: id, arguments: arguments)
        default:
            return toolError(id: id, text: "Unknown tool: \(name)")
        }
    }

    private func handleListWindows(id: Any, arguments: [String: Any]) -> [String: Any] {
        let filter = arguments["filter"] as? String

        var allWindows: [TerminalWindow] = []
        allWindows.append(contentsOf: TerminalBackend.listWindows(filter: filter))
        allWindows.append(contentsOf: GhosttyBackend.listWindows(filter: filter))

        let wrapper = ListWindowsResult(windows: allWindows)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        guard let jsonData = try? encoder.encode(wrapper),
              let text = String(data: jsonData, encoding: .utf8) else {
            return toolError(id: id, text: "Failed to encode window list")
        }

        return toolResult(id: id, text: text)
    }

    private func handleGetContents(id: Any, arguments: [String: Any]) -> [String: Any] {
        guard let handle = arguments["handle"] as? String, !handle.isEmpty else {
            return toolError(id: id, text: "handle is required")
        }

        let limit: Int
        if let l = arguments["limit"] as? Int {
            limit = l
        } else if let l = arguments["limit"] as? Double {
            limit = Int(l)
        } else {
            limit = 100
        }

        let parts = handle.split(separator: ":", maxSplits: 2)
        guard parts.count == 3 else {
            return toolError(id: id, text: "invalid handle format: \(handle)")
        }

        let backend = String(parts[0])

        switch backend {
        case "terminal":
            guard let windowID = Int(parts[1]), let tabIndex = Int(parts[2]) else {
                return toolError(id: id, text: "invalid handle format: \(handle)")
            }
            let result = TerminalBackend.getContents(windowID: windowID, tabIndex: tabIndex, limit: limit)
            switch result {
            case .success(let content):
                return toolResult(id: id, text: content)
            case .failure(let error):
                return toolError(id: id, text: error.localizedDescription)
            }

        case "ghostty":
            guard let windowIndex = Int(parts[1]), let paneIndex = Int(parts[2]) else {
                return toolError(id: id, text: "invalid handle format: \(handle)")
            }
            let result = GhosttyBackend.getContents(windowIndex: windowIndex, paneIndex: paneIndex, limit: limit)
            switch result {
            case .success(let content):
                return toolResult(id: id, text: content)
            case .failure(let error):
                return toolError(id: id, text: error.localizedDescription)
            }

        default:
            return toolError(id: id, text: "unknown backend: \(backend)")
        }
    }

    // MARK: - JSON-RPC helpers

    func jsonrpcResult(id: Any, result: [String: Any]) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "result": result]
    }

    func jsonrpcError(id: Any, code: Int, message: String) -> [String: Any] {
        return ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    func toolResult(id: Any, text: String) -> [String: Any] {
        return jsonrpcResult(id: id, result: [
            "content": [["type": "text", "text": text]]
        ])
    }

    func toolError(id: Any, text: String) -> [String: Any] {
        return jsonrpcResult(id: id, result: [
            "isError": true,
            "content": [["type": "text", "text": text]]
        ])
    }
}
