import Foundation
import KBStatusHID

/// Prints every status report the dongle sends. Usage: kbstatus [--hex]
setvbuf(stdout, nil, _IOLBF, 0)

let reader = RawHIDReader()
reader.onConnectionChange = { name, connected in print("\(connected ? "attached" : "detached"): \(name)") }
reader.onReport = { print($0) }
if CommandLine.arguments.contains("--hex") {
    reader.onRawReport = { print($0.map { String(format: "%02x", $0) }.joined(separator: " ")) }
}
if let error = reader.start() {
    fputs(error + "\n", stderr)
    exit(1)
}
print("waiting for a raw HID device...")
CFRunLoopRun()
