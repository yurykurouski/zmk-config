import Foundation

/// What the Mac wants shown in the dongle's info panel.
public struct DisplayInfo: Equatable {
    public var volume: Int
    public var muted: Bool
    public var volumeAvailable: Bool
    public var language: String

    public init(volume: Int = 0, muted: Bool = false, volumeAvailable: Bool = true, language: String = "") {
        self.volume = volume
        self.muted = muted
        self.volumeAvailable = volumeAvailable
        self.language = language
    }
}

/// Mac → dongle Raw HID output report (see docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md).
/// Byte 0 is the type: 0x01 info state (0x00 is the existing state request).
public enum DisplayProtocol {
    public static let reportSize = 32
    static let stateType: UInt8 = 0x01

    /// [0] type, [1] volume 0–100, [2] flags (bit0 muted, bit1 volume available; bits 2–3 reserved),
    /// [3–5] language code, space padded.
    public static func stateReport(_ info: DisplayInfo) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: reportSize)
        report[0] = stateType
        report[1] = UInt8(min(max(info.volume, 0), 100))
        report[2] = (info.muted ? 0b0001 : 0) | (info.volumeAvailable ? 0b0010 : 0)
        let language = Array(info.language.utf8.prefix(3)) + [UInt8](repeating: 0x20, count: max(0, 3 - info.language.utf8.count))
        report.replaceSubrange(3..<6, with: language)
        return report
    }
}
