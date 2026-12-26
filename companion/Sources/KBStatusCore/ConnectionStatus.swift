import Foundation

/// How far the app has got in talking to the dongle.
public enum ConnectionStatus: Equatable {
    /// The HID manager could not be opened, usually because Input Monitoring is not allowed.
    case blocked(String)
    case disconnected
    /// The dongle is attached but has not sent a status report yet.
    case waiting
    case connected

    public init(errorMessage: String?, attached: Bool, hasReport: Bool) {
        if let errorMessage {
            self = .blocked(errorMessage)
        } else if !attached {
            self = .disconnected
        } else {
            self = hasReport ? .connected : .waiting
        }
    }

    /// Whether the menu bar should warn that the app cannot reach the dongle.
    public var needsAttention: Bool {
        switch self {
        case .blocked, .disconnected: return true
        case .waiting, .connected: return false
        }
    }
}
