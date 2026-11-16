import Foundation

/// Decides what to send to the dongle display. `write` delivers one 32-byte report and returns
/// whether it succeeded. Content is only re-sent when it changed, except the periodic `heartbeat`,
/// and anything whose write failed is retried on the next call. Main thread only.
public final class DisplaySender {
    private struct StateFields: Equatable {
        var volume: Int
        var muted: Bool
        var volumeAvailable: Bool
        var playing: Bool
        var trackValid: Bool
        var language: String

        init(_ info: DisplayInfo) {
            volume = min(max(info.volume, 0), 100)
            muted = info.muted
            volumeAvailable = info.volumeAvailable
            playing = info.playing
            trackValid = info.trackValid
            language = info.language
        }
    }

    /// Every this many heartbeats (30 s at the app's 5 s period) both text fields are sent again, so a
    /// chunk the dongle dropped without the Mac noticing is repaired.
    public static let textRefreshInterval = 6

    private let write: ([UInt8]) -> Bool
    private var heartbeatsSinceTextRefresh = 0
    private var latest: DisplayInfo?
    private var sentState: StateFields?
    private var sentArtist: String?
    private var sentTitle: String?

    public init(write: @escaping ([UInt8]) -> Bool) {
        self.write = write
    }

    /// Sends whatever differs from what the dongle last received.
    public func update(_ info: DisplayInfo) {
        latest = info
        flush()
    }

    /// Sends one state report so the dongle knows the Mac is still there, retries any text whose
    /// write failed, and every `textRefreshInterval` calls resends both text fields.
    public func heartbeat() {
        guard let info = latest else { return }
        heartbeatsSinceTextRefresh += 1
        if heartbeatsSinceTextRefresh >= Self.textRefreshInterval {
            heartbeatsSinceTextRefresh = 0
            sentArtist = nil
            sentTitle = nil
        }
        sendState(info)
        flushText(info)
    }

    /// Sends everything again (use when the dongle reattaches).
    public func resendAll() {
        guard latest != nil else { return }
        sentState = nil
        sentArtist = nil
        sentTitle = nil
        flush()
    }

    private func flush() {
        guard let info = latest else { return }
        if sentState != StateFields(info) { sendState(info) }
        flushText(info)
    }

    private func flushText(_ info: DisplayInfo) {
        if sentArtist != info.artist { sendText(.artist, info.artist) }
        if sentTitle != info.title { sendText(.title, info.title) }
    }

    private func sendState(_ info: DisplayInfo) {
        sentState = write(DisplayProtocol.stateReport(info)) ? StateFields(info) : nil
    }

    private func sendText(_ field: TextField, _ text: String) {
        // Write every chunk even after a failure would not help: a partial field is dropped by the
        // dongle, so on failure the whole field stays unsent and is retried as a whole.
        var ok = true
        for report in DisplayProtocol.textReports(field: field, text: text) where ok {
            ok = write(report)
        }
        let sent: String? = ok ? text : nil
        switch field {
        case .artist: sentArtist = sent
        case .title: sentTitle = sent
        }
    }
}
