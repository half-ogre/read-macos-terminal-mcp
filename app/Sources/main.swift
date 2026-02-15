import SwiftUI

if CommandLine.arguments.contains("--stdio") {
    MCPServer().run()
} else {
    ReadTerminalApp.main()
}
