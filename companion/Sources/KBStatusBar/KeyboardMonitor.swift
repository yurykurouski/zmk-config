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
    private let reader: RawHIDReader
    private let sender: DisplaySender
    @Published private(set) var info = DisplayInfo()
    private let language = LanguageMonitor()
    private let volume = VolumeMonitor()
    private var heartbeat: Timer?
    /// Held for the app's lifetime: App Nap would delay the heartbeat past the dongle's 15 s timeout.
    private var activity: NSObjectProtocol?
    private var tracker = LowBatteryTracker()
    /// UNUserNotificationCenter crashes without an app bundle (e.g. under `swift run`).
    private let canNotify = Bundle.main.bundleIdentifier != nil

    init() {
        let reader = RawHIDReader()
        self.reader = reader
        sender = DisplaySender { reader.write($0) }

        reader.onConnectionChange = { [weak self] _, attached in
            guard let self else { return }
            self.connected = reader.deviceCount > 0
            if !self.connected { self.report = nil }
            if attached {
                // A (re)attached dongle knows nothing yet: send the state again.
                self.sender.resendAll()
            }
        }
        reader.onReport = { [weak self] in self?.handle($0) }
        errorMessage = reader.start()
        startDisplayFeeds()

        if canNotify {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    /// Feeds the dongle's info panel: language and volume changes go out immediately, and a
    /// heartbeat every 5 s keeps the panel from timing out on the dongle.
    private func startDisplayFeeds() {
        language.onChange = { [weak self] code in self?.updateInfo { $0.language = code } }
        volume.onChange = { [weak self] state in
            self?.updateInfo {
                $0.volume = state.volume
                $0.muted = state.muted
                $0.volumeAvailable = state.available
            }
        }
        language.start()
        volume.start()
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Keeping the keyboard dongle's info panel up to date"
        )
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.sender.heartbeat() }
        // .common, not .default: the default mode is paused while a menu or control is being tracked.
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
    }

    private func updateInfo(_ change: (inout DisplayInfo) -> Void) {
        change(&info)
        sender.update(info)
    }

    var status: ConnectionStatus {
        ConnectionStatus(errorMessage: errorMessage, attached: connected, hasReport: report != nil)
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
