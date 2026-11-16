import Foundation

public enum Half: String, CaseIterable {
    case left = "Left"
    case right = "Right"
}

/// Decides when to warn about a low battery: once when a half drops to the threshold, then not again
/// until it has recovered past `rearmAbove` (hysteresis, so a value hovering around the threshold or a
/// charge-then-drain cycle doesn't spam notifications).
public struct LowBatteryTracker {
    public let threshold: Int
    public let rearmAbove: Int
    private var armed: [Half: Bool] = [.left: true, .right: true]

    public init(threshold: Int = 20, rearmAbove: Int = 30) {
        self.threshold = threshold
        self.rearmAbove = rearmAbove
    }

    public func isLow(_ level: Int?) -> Bool {
        guard let level else { return false }
        return level <= threshold
    }

    /// Feeds a new report; returns the halves that just became low and should be announced.
    public mutating func update(left: Int?, right: Int?) -> [(half: Half, level: Int)] {
        var alerts: [(Half, Int)] = []
        for (half, level) in [(Half.left, left), (Half.right, right)] {
            guard let level else { continue }
            if level >= rearmAbove {
                armed[half] = true
            } else if level <= threshold, armed[half] == true {
                armed[half] = false
                alerts.append((half, level))
            }
        }
        return alerts
    }
}
