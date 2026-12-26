import AppKit
import KBStatusCore
import SwiftUI

/// The window that opens from the menu bar item. Takes plain values so it can be rendered without a dongle.
struct StatusPanel: View {
    let status: ConnectionStatus
    let report: StatusReport?
    let layerName: String?
    let activeLayerNames: String?
    let info: DisplayInfo
    let isLow: (Int?) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            content
            Divider()
            HStack {
                Spacer()
                Button("Quit KBStatus") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    // MARK: - Connection

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: status.needsAttention ? "exclamationmark.triangle.fill" : "keyboard")
                .foregroundStyle(status.needsAttention ? Color.orange : Color.primary)
            Text("Sofle").font(.headline)
            Spacer()
            Circle().fill(statusColor).frame(width: 8, height: 8)
            Text(statusText).font(.callout).foregroundStyle(.secondary)
        }
    }

    private var statusText: String {
        switch status {
        case .blocked: return "No access"
        case .disconnected: return "Not connected"
        case .waiting: return "Connecting…"
        case .connected: return "Connected"
        }
    }

    private var statusColor: Color {
        switch status {
        case .blocked, .disconnected: return .orange
        case .waiting: return .yellow
        case .connected: return .green
        }
    }

    @ViewBuilder
    private var content: some View {
        switch status {
        case .blocked(let message):
            hint(message + " Then quit and reopen KBStatus.")
            Button("Open Input Monitoring Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                    NSWorkspace.shared.open(url)
                }
            }
        case .disconnected:
            hint("Plug the dongle into this Mac. It keeps showing layers, batteries and typing speed on its own "
                + "screen without this app; only volume and language need it.")
        case .waiting:
            hint("Waiting for keyboard data…")
        case .connected:
            if let report { keyboard(report) }
            Divider()
            display
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Keyboard

    private func keyboard(_ report: StatusReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            row("Layer", layerName ?? "?")
            if report.activeLayers.count > 1, let activeLayerNames {
                row("Active layers", activeLayerNames)
            }
            row("Typing speed", "\(report.wpm) WPM")
            battery("Left", report.leftBattery)
            battery("Right", report.rightBattery)
            battery("Dongle", report.dongleBattery)
        }
    }

    private func battery(_ name: String, _ level: Int?) -> some View {
        HStack(spacing: 8) {
            Text(name).foregroundStyle(.secondary)
            Spacer()
            LevelBar(level: level ?? 0, color: isLow(level) ? .red : .green)
            Text(level.map { "\($0)%" } ?? "–")
                .monospacedDigit()
                .foregroundStyle(isLow(level) ? Color.red : Color.primary)
                .frame(width: 42, alignment: .trailing)
        }
    }

    // MARK: - Dongle display

    private var display: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sent to the dongle display").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text("Volume").foregroundStyle(.secondary)
                Spacer()
                if info.volumeAvailable, !info.muted { LevelBar(level: info.volume, color: .accentColor) }
                Text(volumeText).monospacedDigit().frame(minWidth: 42, alignment: .trailing)
            }
            row("Language", info.language.isEmpty ? "–" : info.language)
        }
    }

    private var volumeText: String {
        guard info.volumeAvailable else { return "n/a" }
        return info.muted ? "Muted" : "\(info.volume)%"
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
    }
}

/// A thin horizontal bar filled to `level` percent.
private struct LevelBar: View {
    let level: Int
    let color: Color
    private let width: CGFloat = 90

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.primary.opacity(0.12))
            Capsule().fill(color).frame(width: width * CGFloat(min(max(level, 0), 100)) / 100)
        }
        .frame(width: width, height: 6)
        .accessibilityHidden(true)
    }
}
