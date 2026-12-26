import Foundation
import KBStatusCore
import KBStatusHID

/// kbstatus                 print every status report the dongle sends (add --hex for raw bytes)
/// kbstatus show [options]  push one info state (volume, mute, language) to the dongle display and exit
///   --volume N --lang XX --mute --no-volume
setvbuf(stdout, nil, _IOLBF, 0)

let args = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    guard let index = args.firstIndex(of: name), index + 1 < args.count else { return nil }
    return args[index + 1]
}

let reader = RawHIDReader()

if args.first == "show" {
    let info = DisplayInfo(
        volume: Int(option("--volume") ?? "") ?? 0,
        muted: args.contains("--mute"),
        volumeAvailable: !args.contains("--no-volume"),
        language: option("--lang") ?? ""
    )

    reader.onConnectionChange = { _, connected in
        guard connected else { return }
        let ok = reader.write(DisplayProtocol.stateReport(info))
        print(ok ? "sent display state" : "write failed")
        exit(ok ? 0 : 1)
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
