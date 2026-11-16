import Foundation

/// The current Spotify track, as published in the `com.spotify.client.PlaybackStateChanged`
/// distributed notification (user info keys `Name`, `Artist`, `Player State`).
public struct SpotifyTrack: Equatable {
    public var artist: String
    public var title: String
    public var playing: Bool

    public init(artist: String, title: String, playing: Bool) {
        self.artist = artist
        self.title = title
        self.playing = playing
    }

    /// Nil when the notification has no usable track. A `Stopped` state yields an empty, not-playing
    /// track; `Paused` keeps the text.
    public init?(userInfo: [AnyHashable: Any]) {
        let state = userInfo["Player State"] as? String
        if state == "Stopped" {
            self.init(artist: "", title: "", playing: false)
            return
        }
        guard let title = userInfo["Name"] as? String, let artist = userInfo["Artist"] as? String else { return nil }
        self.init(artist: artist, title: title, playing: state == "Playing")
    }
}
