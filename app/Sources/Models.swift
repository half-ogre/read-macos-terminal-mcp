import Foundation

struct TerminalTab: Codable {
    let handle: String
    let title: String?
    let tty: String?
    let busy: Bool?
    let processes: [String]?
}

struct TerminalWindow: Codable {
    let title: String
    let terminal: String
    let tabs: [TerminalTab]
}

struct ListWindowsResult: Codable {
    let windows: [TerminalWindow]
}
