import SwiftUI

struct SetupView: View {
    @ObservedObject var permissionManager: PermissionManager

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Read macOS Terminal MCP Setup")
                .font(.title)
                .bold()

            Text("This app needs the following permissions to read terminal contents.")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 16) {
                PermissionRow(
                    title: "Accessibility",
                    description: "Required to read Ghostty terminal panes via the Accessibility API.",
                    granted: permissionManager.accessibilityGranted,
                    action: { permissionManager.requestAccessibility() }
                )

                PermissionRow(
                    title: "Automation (Terminal.app)",
                    description: "Required to read Terminal.app window contents via AppleScript.",
                    granted: permissionManager.automationGranted,
                    action: { permissionManager.requestAutomation() }
                )
            }

            Spacer()

            if permissionManager.allPermissionsGranted {
                Label("All permissions granted. Ready to use.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 350)
    }
}

struct PermissionRow: View {
    let title: String
    let description: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(granted ? .green : .red)
                .font(.title2)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !granted {
                Button("Grant") {
                    action()
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(.background))
    }
}
