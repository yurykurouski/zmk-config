// One-off probe: does Spotify's distributed notification carry the track on this Mac?
// Run:  swift companion/Scripts/spotify-probe.swift
// Then play, pause and skip a track in Spotify and watch the output. Stop with Ctrl-C.
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let formatter = ISO8601DateFormatter()

DistributedNotificationCenter.default().addObserver(
    forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
    object: nil,
    queue: .main
) { note in
    print("[\(formatter.string(from: Date()))] PlaybackStateChanged")
    print("  userInfo: \(note.userInfo ?? [:])")
}

print("listening for com.spotify.client.PlaybackStateChanged ... (Ctrl-C to stop)")
RunLoop.main.run()
