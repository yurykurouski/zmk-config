import Foundation

/// Raw HID identifiers the dongle firmware exposes (CONFIG_RAW_HID_USAGE_PAGE / CONFIG_RAW_HID_USAGE).
public enum RawHID {
    /// ZMK's default USB and Bluetooth IDs. QMK keyboards expose the same usage page and usage, so without
    /// these the app would take one for the dongle.
    public static let vendorID = 0x1D50
    public static let productID = 0x615E
    public static let usagePage = 0xFF60
    public static let usage = 0x61
    public static let reportSize = 32
}

/// One status report from src/hid_status/hid_status.c. Layout:
/// [0] version, [1] highest layer, [2...5] active layer bitmask (LE),
/// [6] dongle battery, [7] peripheral 0 battery, [8] peripheral 1 battery (0xFF = unknown), [9] WPM.
public struct StatusReport: Equatable {
    public static let supportedVersion: UInt8 = 1
    public static let minimumLength = 10
    static let unknownBattery: UInt8 = 0xFF

    public let highestLayer: Int
    public let activeLayers: [Int]
    public let dongleBattery: Int?
    /// Indexed by the dongle's peripheral slot. Slots follow the dongle's pairing order; on this
    /// keyboard slot 0 is the left half and slot 1 the right (verified against known battery levels).
    public let peripheralBatteries: [Int?]
    public var leftBattery: Int? { peripheralBatteries[0] }
    public var rightBattery: Int? { peripheralBatteries[1] }
    public let wpm: Int

    public init?(bytes: [UInt8]) {
        guard bytes.count >= Self.minimumLength, bytes[0] == Self.supportedVersion else { return nil }

        highestLayer = Int(bytes[1])
        let mask = UInt32(bytes[2]) | UInt32(bytes[3]) << 8 | UInt32(bytes[4]) << 16 | UInt32(bytes[5]) << 24
        activeLayers = (0..<32).filter { mask & (1 << UInt32($0)) != 0 }
        dongleBattery = Self.battery(bytes[6])
        peripheralBatteries = [Self.battery(bytes[7]), Self.battery(bytes[8])]
        wpm = Int(bytes[9])
    }

    private static func battery(_ byte: UInt8) -> Int? {
        byte == unknownBattery ? nil : Int(byte)
    }
}

extension StatusReport: CustomStringConvertible {
    public var description: String {
        func pct(_ value: Int?) -> String { value.map { "\($0)%" } ?? "?" }
        let layers = activeLayers.map(String.init).joined(separator: ",")
        return "layer \(highestLayer) [active: \(layers)]  dongle=\(pct(dongleBattery)) "
            + "L=\(pct(leftBattery)) R=\(pct(rightBattery))  wpm=\(wpm)"
    }
}
