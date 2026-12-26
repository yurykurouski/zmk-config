// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "kbstatus",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure logic (report decoding, layer names, low-battery alerts); no IOKit/AppKit, unit-tested.
        .target(name: "KBStatusCore"),
        // IOKit Raw HID transport shared by the CLI and the menu bar app.
        .target(name: "KBStatusHID", dependencies: ["KBStatusCore"]),
        // Command line reader: prints every status report the dongle sends.
        .executableTarget(name: "kbstatus", dependencies: ["KBStatusHID"]),
        // Menu bar app. Build the .app bundle with ./build-app.sh (notifications need a bundle).
        .executableTarget(name: "KBStatusBar", dependencies: ["KBStatusHID", "KBStatusCore"]),
        .testTarget(name: "KBStatusCoreTests", dependencies: ["KBStatusCore"]),
    ]
)
