import ApplicationServices
import Foundation

enum GhosttyBackend {
    static func listWindows(filter: String?) -> [TerminalWindow] {
        guard checkAccessibilityPermission() else { return [] }
        guard let pid = findGhosttyPID() else { return [] }

        let axWindows = getAXWindows(pid: pid)
        var windows: [TerminalWindow] = []

        for (i, axWindow) in axWindows.enumerated() {
            let windowTitle = getTitle(axWindow) ?? "Window \(i)"

            // Apply filter at window level
            if let filter = filter?.lowercased(), !filter.isEmpty {
                if !windowTitle.lowercased().contains(filter) {
                    continue
                }
            }

            let tabButtons = findTabButtons(in: axWindow)

            if tabButtons.isEmpty {
                // No tab bar — single tab window, use the text area directly
                let textAreas = findTextAreas(in: axWindow)
                var tabs: [TerminalTab] = []
                for (j, textArea) in textAreas.enumerated() {
                    let label = getDescription(textArea) ?? "Pane \(j)"
                    tabs.append(TerminalTab(
                        handle: "ghostty:\(i):\(j)",
                        title: label,
                        tty: nil,
                        busy: nil,
                        processes: nil
                    ))
                }
                windows.append(TerminalWindow(
                    title: windowTitle,
                    terminal: "Ghostty",
                    tabs: tabs
                ))
            } else {
                // Multiple tabs — enumerate from the tab bar
                var tabs: [TerminalTab] = []
                for (j, tabButton) in tabButtons.enumerated() {
                    let tabTitle = getTitle(tabButton) ?? "Tab \(j)"
                    let isActive = (getValue(tabButton) == "1")
                    let displayTitle = isActive ? "\(tabTitle) (active)" : tabTitle
                    tabs.append(TerminalTab(
                        handle: "ghostty:\(i):\(j)",
                        title: displayTitle,
                        tty: nil,
                        busy: nil,
                        processes: nil
                    ))
                }
                windows.append(TerminalWindow(
                    title: windowTitle,
                    terminal: "Ghostty",
                    tabs: tabs
                ))
            }
        }

        return windows
    }

    static func getContents(windowIndex: Int, paneIndex: Int, limit: Int) -> Result<String, Error> {
        guard checkAccessibilityPermission() else {
            return .failure(AXError.accessibilityNotPermitted)
        }

        guard let pid = findGhosttyPID() else {
            return .failure(AXError.ghosttyNotRunning)
        }

        let axWindows = getAXWindows(pid: pid)
        guard windowIndex >= 0 && windowIndex < axWindows.count else {
            return .failure(AXError.windowNotFound(index: windowIndex))
        }

        let axWindow = axWindows[windowIndex]
        let tabButtons = findTabButtons(in: axWindow)

        if tabButtons.isEmpty {
            // No tab bar — read the text area directly
            let textAreas = findTextAreas(in: axWindow)
            guard paneIndex >= 0 && paneIndex < textAreas.count else {
                return .failure(AXError.paneNotFound(index: paneIndex))
            }
            return readTextArea(textAreas[paneIndex], limit: limit)
        }

        guard paneIndex >= 0 && paneIndex < tabButtons.count else {
            return .failure(AXError.paneNotFound(index: paneIndex))
        }

        // Only the active tab's content is accessible via Ghostty's AX API
        let isActive = (getValue(tabButtons[paneIndex]) == "1")
        guard isActive else {
            let tabTitle = getTitle(tabButtons[paneIndex]) ?? "Tab \(paneIndex)"
            return .failure(AXError.tabNotActive(title: tabTitle))
        }

        let textAreas = findTextAreas(in: axWindow)
        guard let textArea = textAreas.first else {
            return .failure(AXError.cannotReadValue)
        }
        return readTextArea(textArea, limit: limit)
    }

    // MARK: - Private helpers

    private static func readTextArea(_ textArea: AXUIElement, limit: Int) -> Result<String, Error> {
        guard let content = getValue(textArea) else {
            return .failure(AXError.cannotReadValue)
        }

        var output = content
        if limit > 0 {
            let lines = content.components(separatedBy: "\n")
            if lines.count > limit {
                output = lines.suffix(limit).joined(separator: "\n")
            }
        }

        return .success(output)
    }

    /// Find AXRadioButton elements with subrole AXTabButton inside the AXTabGroup
    private static func findTabButtons(in window: AXUIElement) -> [AXUIElement] {
        let children = getChildren(window)
        for child in children {
            if getRole(child) == "AXTabGroup" {
                return getChildren(child).filter { element in
                    getRole(element) == "AXRadioButton" && getSubrole(element) == "AXTabButton"
                }
            }
        }
        return []
    }
}
