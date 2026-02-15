import AppKit
import ApplicationServices

enum AXError: Error, CustomStringConvertible {
    case ghosttyNotRunning
    case accessibilityNotPermitted
    case windowNotFound(index: Int)
    case paneNotFound(index: Int)
    case cannotReadValue
    case tabNotActive(title: String)

    var description: String {
        switch self {
        case .ghosttyNotRunning:
            return "Ghostty is not running"
        case .accessibilityNotPermitted:
            return "Accessibility permission not granted. Open ReadTerminal and grant Accessibility access in System Settings."
        case .windowNotFound(let index):
            return "Window at index \(index) not found"
        case .paneNotFound(let index):
            return "Pane at index \(index) not found"
        case .cannotReadValue:
            return "Cannot read text content from pane"
        case .tabNotActive(let title):
            return "Tab \"\(title)\" is not active. Only the active Ghostty tab can be read."
        }
    }
}

func checkAccessibilityPermission(prompt: Bool = false) -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt] as CFDictionary
    return AXIsProcessTrustedWithOptions(options)
}

func checkAutomationPermission() -> Bool {
    let script = NSAppleScript(source: """
        tell application "Terminal"
            return name
        end tell
    """)
    var errorDict: NSDictionary?
    script?.executeAndReturnError(&errorDict)
    guard let errorDict else { return true }
    // -1743 = "not authorized" — the only error that means permission is denied
    let errorNumber = errorDict[NSAppleScript.errorNumber] as? Int ?? 0
    return errorNumber != -1743
}

func findGhosttyPID() -> pid_t? {
    let apps = NSWorkspace.shared.runningApplications
    for app in apps {
        if app.bundleIdentifier == "com.mitchellh.ghostty" {
            return app.processIdentifier
        }
    }
    return nil
}

func getAXWindows(pid: pid_t) -> [AXUIElement] {
    let appElement = AXUIElementCreateApplication(pid)
    var windowsValue: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue)
    guard result == .success, let windows = windowsValue as? [AXUIElement] else {
        return []
    }
    return windows
}

func getAXAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    guard result == .success else { return nil }
    return value
}

func getStringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
    guard let value = getAXAttribute(element, attribute) else { return nil }
    return value as? String
}

func getRole(_ element: AXUIElement) -> String? {
    return getStringAttribute(element, kAXRoleAttribute)
}

func getTitle(_ element: AXUIElement) -> String? {
    return getStringAttribute(element, kAXTitleAttribute)
}

func getValue(_ element: AXUIElement) -> String? {
    return getStringAttribute(element, kAXValueAttribute)
}

func getDescription(_ element: AXUIElement) -> String? {
    return getStringAttribute(element, kAXDescriptionAttribute)
}

func getSubrole(_ element: AXUIElement) -> String? {
    return getStringAttribute(element, kAXSubroleAttribute)
}

func getChildren(_ element: AXUIElement) -> [AXUIElement] {
    guard let value = getAXAttribute(element, kAXChildrenAttribute),
          let children = value as? [AXUIElement] else {
        return []
    }
    return children
}

/// Recursively find all AXTextArea elements within an element
func findTextAreas(in element: AXUIElement) -> [AXUIElement] {
    var results: [AXUIElement] = []
    let children = getChildren(element)
    for child in children {
        if getRole(child) == "AXTextArea" {
            results.append(child)
        } else {
            results.append(contentsOf: findTextAreas(in: child))
        }
    }
    return results
}
