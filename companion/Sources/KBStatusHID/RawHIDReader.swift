import Foundation
import IOKit.hid
import KBStatusCore

/// Finds the dongle's Raw HID interface (ZMK's IDs, usage page 0xFF60) and delivers decoded status reports.
/// All callbacks run on the main run loop. The dongle replies to an all-zero report with its
/// current state, so one is sent on every attach.
public final class RawHIDReader {
    public var onReport: ((StatusReport) -> Void)?
    /// Raw bytes of every report, before decoding (for debugging).
    public var onRawReport: (([UInt8]) -> Void)?
    /// Called with the device description and whether it is now attached.
    public var onConnectionChange: ((_ name: String, _ connected: Bool) -> Void)?
    /// Number of matching devices currently attached.
    public private(set) var deviceCount = 0

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    /// Input report buffers must outlive the callbacks, so keep one per attached device.
    private var buffers: [UnsafeMutableRawPointer: UnsafeMutablePointer<UInt8>] = [:]
    private var devices: [UnsafeMutableRawPointer: IOHIDDevice] = [:]

    public init() {}

    /// Starts matching. Returns an IOReturn error description if the HID manager could not be opened
    /// (typically a missing Input Monitoring permission).
    @discardableResult
    public func start() -> String? {
        let matching: [String: Any] = [
            kIOHIDVendorIDKey: RawHID.vendorID,
            kIOHIDProductIDKey: RawHID.productID,
            kIOHIDDeviceUsagePageKey: RawHID.usagePage,
            kIOHIDDeviceUsageKey: RawHID.usage,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            Unmanaged<RawHIDReader>.fromOpaque(context!).takeUnretainedValue().attached(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            Unmanaged<RawHIDReader>.fromOpaque(context!).takeUnretainedValue().detached(device)
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            return "IOHIDManagerOpen failed (0x\(String(UInt32(bitPattern: result), radix: 16))). "
                + "Grant Input Monitoring in System Settings > Privacy & Security."
        }
        return nil
    }

    /// Writes one output report (report ID 0) to every attached device. Returns false if no device is
    /// attached or any write fails. Call on the main thread, like every other method here.
    @discardableResult
    public func write(_ report: [UInt8]) -> Bool {
        guard !devices.isEmpty else { return false }
        var allSucceeded = true
        for device in devices.values where !Self.send(report, to: device) {
            allSucceeded = false
        }
        return allSucceeded
    }

    @discardableResult
    private static func send(_ report: [UInt8], to device: IOHIDDevice) -> Bool {
        IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, report, report.count) == kIOReturnSuccess
    }

    private func attached(_ device: IOHIDDevice) {
        let key = Unmanaged.passUnretained(device).toOpaque()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: RawHID.reportSize)
        buffers[key] = buffer
        devices[key] = device
        deviceCount += 1

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, buffer, RawHID.reportSize, { context, _, _, _, _, report, length in
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<RawHIDReader>.fromOpaque(context!).takeUnretainedValue().received(bytes)
        }, context)

        // An all-zero report (type 0x00) asks the dongle for its current state.
        Self.send([UInt8](repeating: 0, count: RawHID.reportSize), to: device)

        onConnectionChange?(Self.name(of: device), true)
    }

    private func detached(_ device: IOHIDDevice) {
        let key = Unmanaged.passUnretained(device).toOpaque()
        buffers.removeValue(forKey: key)?.deallocate()
        devices.removeValue(forKey: key)
        deviceCount = max(0, deviceCount - 1)
        onConnectionChange?(Self.name(of: device), false)
    }

    private func received(_ bytes: [UInt8]) {
        onRawReport?(bytes)
        if let report = StatusReport(bytes: bytes) {
            onReport?(report)
        }
    }

    private static func name(of device: IOHIDDevice) -> String {
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "unknown"
        let vendor = IOHIDDeviceGetProperty(device, kIOHIDVendorIDKey as CFString) as? Int ?? 0
        let id = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        return "\(product) (\(String(format: "%04x:%04x", vendor, id)))"
    }
}
