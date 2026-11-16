import AppKit
import SwiftUI

@main
struct KBStatusBarApp: App {
    @StateObject private var monitor = KeyboardMonitor()

    init() {
        // No Dock icon, even when launched outside an app bundle.
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(monitor: monitor)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var monitor: KeyboardMonitor

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: monitor.anyHalfLow ? "keyboard.badge.exclamationmark" : "keyboard")
            Text(monitor.layerName ?? "–")
        }
    }
}

private struct MenuContent: View {
    @ObservedObject var monitor: KeyboardMonitor

    var body: some View {
        if let error = monitor.errorMessage {
            Text(error)
        } else if let report = monitor.report {
            Text("Layer: \(monitor.layerName ?? "?")")
            if report.activeLayers.count > 1, let active = monitor.activeLayerNames {
                Text("Active: \(active)")
            }
            Divider()
            Text("Left: \(battery(report.leftBattery))")
            Text("Right: \(battery(report.rightBattery))")
            Text("Dongle: \(battery(report.dongleBattery))")
            Divider()
            Text("Typing speed: \(report.wpm) WPM")
        } else if monitor.connected {
            Text("Waiting for keyboard data…")
        } else {
            Text("Keyboard dongle not connected")
        }
        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func battery(_ level: Int?) -> String {
        guard let level else { return "unknown" }
        return monitor.isLow(level) ? "\(level)% (low)" : "\(level)%"
    }
}
