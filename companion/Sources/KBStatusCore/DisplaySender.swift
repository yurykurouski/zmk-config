import Foundation

/// Decides when to send the info state to the dongle display. `write` delivers one 32-byte report and
/// returns whether it succeeded. A report is sent when something changed, on every `heartbeat`, and
/// again if an earlier write failed. Main thread only.
public final class DisplaySender {
    private let write: ([UInt8]) -> Bool
    private var latest: DisplayInfo?
    private var sent: DisplayInfo?

    public init(write: @escaping ([UInt8]) -> Bool) {
        self.write = write
    }

    /// Sends the state if it differs from what the dongle last received.
    public func update(_ info: DisplayInfo) {
        latest = info
        if sent != info { send(info) }
    }

    /// Sends the state so the dongle knows the Mac is still there (it hides the panel otherwise).
    public func heartbeat() {
        guard let info = latest else { return }
        send(info)
    }

    /// Sends the state again (use when the dongle reattaches).
    public func resendAll() {
        guard let info = latest else { return }
        send(info)
    }

    private func send(_ info: DisplayInfo) {
        sent = write(DisplayProtocol.stateReport(info)) ? info : nil
    }
}
