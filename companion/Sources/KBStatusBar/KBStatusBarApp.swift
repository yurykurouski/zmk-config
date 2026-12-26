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
            StatusPanel(
                status: monitor.status,
                report: monitor.report,
                layerName: monitor.layerName,
                activeLayerNames: monitor.activeLayerNames,
                info: monitor.info,
                isLow: monitor.isLow
            )
        } label: {
            MenuBarLabel(status: monitor.status, layerName: monitor.layerName, batteryLow: monitor.anyHalfLow)
        }
        .menuBarExtraStyle(.window)
    }
}
