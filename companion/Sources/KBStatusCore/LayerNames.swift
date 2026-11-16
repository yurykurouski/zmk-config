import Foundation

/// Maps layer indices to display names. The dongle only sends numbers, so names come from the
/// optional file ~/.config/kbstatus/layers.json (a JSON array of strings, index = layer number).
public struct LayerNames: Equatable {
    /// Order of the layers in config/sofle.keymap.
    public static let keymapDefaults = ["Default", "Game", "Lower", "Raise", "Adjust", "GameMod", "GameRaise", "Auto"]

    public static var configURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/kbstatus/layers.json")
    }

    private let names: [String]

    public init(names: [String] = LayerNames.keymapDefaults) {
        self.names = names
    }

    /// Uses `data` if it is a JSON array of strings, otherwise the keymap defaults.
    public init(json data: Data?) {
        if let data, let decoded = try? JSONDecoder().decode([String].self, from: data) {
            self.init(names: decoded)
        } else {
            self.init()
        }
    }

    public static func load() -> LayerNames {
        LayerNames(json: try? Data(contentsOf: configURL))
    }

    public func name(for layer: Int) -> String {
        names.indices.contains(layer) ? names[layer] : "Layer \(layer)"
    }
}
