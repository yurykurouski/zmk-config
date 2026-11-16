import Foundation
import KBStatusCore
import KBStatusHID

/// kbstatus                 print every status report the dongle sends (add --hex for raw bytes)
/// kbstatus show [options]  push one info state + artist/title to the dongle display and exit
///   --artist A --title T --volume N --lang XX --mute --playing --burst N
setvbuf(stdout, nil, _IOLBF, 0)

let args = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
    return args[index + 1]
}

let reader = RawHIDReader()

if args.first == "show" {
    let artist = option("--artist") ?? ""
    let title = option("--title") ?? ""
    let info = DisplayInfo(
        volume: Int(option("--volume") ?? "") ?? 0,
        muted: args.contains("--mute"),
        volumeAvailable: true,
        playing: args.contains("--playing"),
        trackValid: !artist.isEmpty || !title.isEmpty,
        language: option("--lang") ?? "",
        artist: artist,
        title: title
    )
    let repeats = max(1, Int(option("--burst") ?? "") ?? 1)

    reader.onConnectionChange = { _, connected in
        guard connected else { return }
        var failures = 0
        for iteration in 1...repeats {
            // Each burst iteration carries its own number in the title, so the screen shows which
            // iteration arrived last (identical repeats would hide dropped reports).
            var current = info
            if repeats > 1 { current.title += " #\(iteration)/\(repeats)" }
            let reports = [DisplayProtocol.stateReport(current)]
                + DisplayProtocol.textReports(field: .artist, text: current.artist)
                + DisplayProtocol.textReports(field: .title, text: current.title)
            for report in reports where !reader.write(report) { failures += 1 }
        }
        print("sent \(repeats) x display update (\(failures) failed writes)")
        exit(failures == 0 ? 0 : 1)
    }
    if let error = reader.start() {
        fputs(error + "\n", stderr)
        exit(1)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        fputs("no device\n", stderr)
        exit(1)
    }
} else {
    reader.onConnectionChange = { name, connected in print("\(connected ? "attached" : "detached"): \(name)") }
    reader.onReport = { print($0) }
    if args.contains("--hex") {
        reader.onRawReport = { print($0.map { String(format: "%02x", $0) }.joined(separator: " ")) }
    }
    if let error = reader.start() {
        fputs(error + "\n", stderr)
        exit(1)
    }
    print("waiting for a raw HID device...")
}

CFRunLoopRun()
