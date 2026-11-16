import Foundation
import KBStatusCore
import KBStatusHID
import UserNotifications

/// Owns the HID reader and publishes the latest keyboard state to the UI.
final class KeyboardMonitor: ObservableObject {
    @Published private(set) var report: StatusReport?
    @Published private(set) var connected = false
    @Published private(set) var errorMessage: String?

    let layerNames = LayerNames.load()
    private let reader = RawHIDReader()
    private var tracker = LowBatteryTracker()
    /// UNUserNotificationCenter crashes without an app bundle (e.g. under `swift run`).
    private let canNotify = Bundle.main.bundleIdentifier != nil

    init() {
        reader.onConnectionChange = { [weak self] _, _ in
            guard let self else { return }
            self.connected = self.reader.deviceCount > 0
            if !self.connected { self.report = nil }
        }
        reader.onReport = { [weak self] in self?.handle($0) }
        errorMessage = reader.start()

        if canNotify {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    var layerName: String? { report.map { layerNames.name(for: $0.highestLayer) } }

    var activeLayerNames: String? {
        report.map { $0.activeLayers.map(layerNames.name(for:)).joined(separator: " + ") }
    }

    func isLow(_ level: Int?) -> Bool { tracker.isLow(level) }

    var anyHalfLow: Bool {
        guard let report else { return false }
        return isLow(report.leftBattery) || isLow(report.rightBattery)
    }

    private func handle(_ report: StatusReport) {
        self.report = report
        for alert in tracker.update(left: report.leftBattery, right: report.rightBattery) {
            notify(title: "\(alert.half.rawValue) half battery low", body: "\(alert.level)% remaining")
        }
    }

    private func notify(title: String, body: String) {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
