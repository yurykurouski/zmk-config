import Carbon
import Foundation
import KBStatusCore

/// Reports the active keyboard layout's language code (EN, RU, ...) and every change to it.
/// Must be started and used on the main thread (TIS requires it).
public final class LanguageMonitor {
    public var onChange: ((String) -> Void)?

    private var code = ""
    private var observer: NSObjectProtocol?

    public init() {}

    public func start() {
        refresh(forceEmit: true)
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in self?.refresh(forceEmit: false) }
    }

    private func refresh(forceEmit: Bool) {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        var languages: [String]?
        if let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) {
            languages = Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String]
        }
        let updated = LanguageCode.code(from: languages, previous: code)
        if updated != code || forceEmit {
            code = updated
            onChange?(updated)
        }
    }
}
