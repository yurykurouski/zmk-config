import KBStatusCore
import SwiftUI

/// The menu bar item: the active layer, or a warning when the app cannot reach the dongle.
struct MenuBarLabel: View {
    let status: ConnectionStatus
    let layerName: String?
    let batteryLow: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
        }
        .accessibilityLabel(status.needsAttention ? "Keyboard dongle not connected" : "Keyboard layer \(text)")
    }

    private var icon: String {
        if status.needsAttention { return "exclamationmark.triangle.fill" }
        return batteryLow ? "keyboard.badge.exclamationmark" : "keyboard"
    }

    private var text: String {
        status.needsAttention ? "No dongle" : layerName ?? "–"
    }
}
