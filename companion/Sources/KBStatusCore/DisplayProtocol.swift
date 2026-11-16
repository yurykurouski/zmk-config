import Foundation

/// What the Mac wants shown in the dongle's info panel.
public struct DisplayInfo: Equatable {
    public var volume: Int
    public var muted: Bool
    public var volumeAvailable: Bool
    public var playing: Bool
    public var trackValid: Bool
    public var language: String
    public var artist: String
    public var title: String

    public init(volume: Int = 0, muted: Bool = false, volumeAvailable: Bool = true, playing: Bool = false,
                trackValid: Bool = false, language: String = "", artist: String = "", title: String = "") {
        self.volume = volume
        self.muted = muted
        self.volumeAvailable = volumeAvailable
        self.playing = playing
        self.trackValid = trackValid
        self.language = language
        self.artist = artist
        self.title = title
    }
}

public enum TextField: UInt8 {
    case artist = 0
    case title = 1
}

/// Mac → dongle Raw HID output reports (see docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md).
/// Byte 0 is the type: 0x01 info state, 0x02 text chunk (0x00 is the existing state request).
public enum DisplayProtocol {
    public static let reportSize = 32
    public static let maxTextLength = 64
    public static let maxChunk = 27
    static let stateType: UInt8 = 0x01
    static let textType: UInt8 = 0x02

    public static func stateReport(_ info: DisplayInfo) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: reportSize)
        report[0] = stateType
        report[1] = UInt8(min(max(info.volume, 0), 100))
        report[2] = (info.muted ? 0b0001 : 0)
            | (info.volumeAvailable ? 0b0010 : 0)
            | (info.playing ? 0b0100 : 0)
            | (info.trackValid ? 0b1000 : 0)
        let language = Array(info.language.utf8.prefix(3)) + [UInt8](repeating: 0x20, count: max(0, 3 - info.language.utf8.count))
        report.replaceSubrange(3..<6, with: language)
        return report
    }

    /// Splits `text` (transliterated to ASCII and cut to 64 characters) into chunk reports.
    /// Empty text yields one report with total 0, which clears the field on the dongle.
    public static func textReports(field: TextField, text: String) -> [[UInt8]] {
        let bytes = Array(Transliterator.ascii(text).utf8.prefix(maxTextLength))
        var reports: [[UInt8]] = []
        var offset = 0
        repeat {
            let chunk = bytes[offset..<min(offset + maxChunk, bytes.count)]
            var report = [UInt8](repeating: 0, count: reportSize)
            report[0] = textType
            report[1] = field.rawValue
            report[2] = UInt8(bytes.count)
            report[3] = UInt8(offset)
            report[4] = UInt8(chunk.count)
            report.replaceSubrange(5..<(5 + chunk.count), with: chunk)
            reports.append(report)
            offset += maxChunk
        } while offset < bytes.count
        return reports
    }
}
