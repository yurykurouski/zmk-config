import AppKit
import Foundation
import KBStatusCore

/// Reports the current Spotify track. Changes come from Spotify's `PlaybackStateChanged`
/// distributed notification; since Spotify only posts on changes, `refreshNow()` reads the current
/// track once with AppleScript (this triggers macOS's Automation prompt for Spotify the first time;
/// if it is denied the monitor just waits for the next notification). `nil` means no track
/// (stopped, or Spotify quit). Main thread only.
public final class SpotifyMonitor {
    public var onChange: ((SpotifyTrack?) -> Void)?

    private static let bundleID = "com.spotify.client"
    private var observers: [NSObjectProtocol] = []

    public init() {}

    public func start() {
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("\(Self.bundleID).PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let info = note.userInfo, let track = SpotifyTrack(userInfo: info) else { return }
            self?.emit(track)
        })

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == Self.bundleID { self?.onChange?(nil) }
        })

        refreshNow()
    }

    /// Reads the current track once (if Spotify is running). Call at start and whenever the dongle
    /// reattaches.
    public func refreshNow() {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty else {
            onChange?(nil)
            return
        }
        let source = """
        tell application id "\(Self.bundleID)"
            if player state is stopped then return ""
            return (name of current track) & linefeed & (artist of current track) & linefeed & (player state as text)
        end tell
        """
        var error: NSDictionary?
        guard let result = NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue else {
            if error != nil { NSLog("kbstatus: reading Spotify failed (Automation permission denied?): \(error!)") }
            return
        }
        let lines = result.components(separatedBy: "\n")
        guard lines.count >= 3 else { emit(nil); return }
        let state = lines[2].prefix(1).uppercased() + lines[2].dropFirst()
        emit(SpotifyTrack(userInfo: ["Name": lines[0], "Artist": lines[1], "Player State": state]))
    }

    private func emit(_ track: SpotifyTrack?) {
        if let track, track.artist.isEmpty, track.title.isEmpty {
            onChange?(nil)
        } else {
            onChange?(track)
        }
    }
}
