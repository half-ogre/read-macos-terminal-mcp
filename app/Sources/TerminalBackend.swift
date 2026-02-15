import AppKit
import Foundation

enum TerminalBackend {
    private static let listWindowsScript = """
    tell application "Terminal"
        set output to "["
        set first_window to true
        repeat with w in windows
            if not first_window then set output to output & ","
            set first_window to false
            set escaped_name to my escapeJSON(name of w)
            set output to output & "{\\"id\\":" & (id of w) & ",\\"name\\":\\"" & escaped_name & "\\",\\"tabs\\":["
            set first_tab to true
            set tab_idx to 1
            repeat with t in tabs of w
                if not first_tab then set output to output & ","
                set first_tab to false
                set escaped_tty to my escapeJSON(tty of t)
                set output to output & "{\\"index\\":" & tab_idx & ",\\"tty\\":\\"" & escaped_tty & "\\",\\"busy\\":" & (busy of t) & ",\\"processes\\":["
                set proc_list to processes of t
                set first_proc to true
                repeat with p in proc_list
                    if not first_proc then set output to output & ","
                    set first_proc to false
                    set escaped_proc to my escapeJSON(p)
                    set output to output & "\\"" & escaped_proc & "\\""
                end repeat
                set output to output & "]}"
                set tab_idx to tab_idx + 1
            end repeat
            set output to output & "]}"
        end repeat
        set output to output & "]"
        return output
    end tell

    on escapeJSON(str)
        set escaped to ""
        repeat with c in characters of (str as text)
            if c is "\\"" then
                set escaped to escaped & "\\\\\\""
            else if c is "\\\\" then
                set escaped to escaped & "\\\\\\\\"
            else
                set escaped to escaped & c
            end if
        end repeat
        return escaped
    end escapeJSON
    """

    struct RawTab: Decodable {
        let index: Int
        let tty: String
        let busy: Bool
        let processes: [String]
    }

    struct RawWindow: Decodable {
        let id: Int
        let name: String
        let tabs: [RawTab]
    }

    static func listWindows(filter: String?) -> [TerminalWindow] {
        let script = NSAppleScript(source: listWindowsScript)
        var errorDict: NSDictionary?
        guard let result = script?.executeAndReturnError(&errorDict) else { return [] }
        let jsonString = result.stringValue ?? ""

        guard let data = jsonString.data(using: .utf8),
              let rawWindows = try? JSONDecoder().decode([RawWindow].self, from: data) else {
            return []
        }

        let filterLower = filter?.lowercased() ?? ""

        var windows: [TerminalWindow] = []
        for w in rawWindows {
            // Apply filter
            if !filterLower.isEmpty {
                let nameMatch = w.name.lowercased().contains(filterLower)
                let processMatch = w.tabs.contains { tab in
                    tab.processes.contains { $0.lowercased().contains(filterLower) }
                }
                if !nameMatch && !processMatch {
                    continue
                }
            }

            var tabs: [TerminalTab] = []
            for t in w.tabs {
                tabs.append(TerminalTab(
                    handle: "terminal:\(w.id):\(t.index)",
                    title: nil,
                    tty: t.tty,
                    busy: t.busy,
                    processes: t.processes
                ))
            }

            windows.append(TerminalWindow(
                title: w.name,
                terminal: "Terminal.app",
                tabs: tabs
            ))
        }

        return windows
    }

    static func getContents(windowID: Int, tabIndex: Int, limit: Int) -> Result<String, Error> {
        let scriptSource = """
        tell application "Terminal"
            set t to tab \(tabIndex) of window id \(windowID)
            return history of t
        end tell
        """

        let script = NSAppleScript(source: scriptSource)
        var errorDict: NSDictionary?
        guard let result = script?.executeAndReturnError(&errorDict) else {
            let msg = (errorDict?[NSAppleScript.errorMessage] as? String) ?? "AppleScript execution failed"
            return .failure(NSError(domain: "TerminalBackend", code: 1, userInfo: [NSLocalizedDescriptionKey: msg]))
        }

        var contents = result.stringValue ?? ""

        // Apply limit (return last N lines)
        if limit > 0 {
            let lines = contents.components(separatedBy: "\n")
            if lines.count > limit {
                contents = lines.suffix(limit).joined(separator: "\n")
            }
        }

        return .success(contents)
    }
}
