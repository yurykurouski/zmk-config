import Foundation

/// Converts arbitrary text to printable ASCII (0x20–0x7E) for the dongle's OLED font, which has no
/// Cyrillic or accented glyphs.
public enum Transliterator {
    private static let cyrillic: [Character: String] = {
        let lower: [Character: String] = [
            "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "yo", "ж": "zh", "з": "z",
            "и": "i", "й": "y", "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r",
            "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh",
            "щ": "shch", "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
            // Belarusian and Ukrainian.
            "і": "i", "ї": "yi", "є": "ye", "ґ": "g", "ў": "u",
        ]
        var table = lower
        for (letter, latin) in lower {
            table[Character(String(letter).uppercased())] = latin.prefix(1).uppercased() + latin.dropFirst()
        }
        return table
    }()

    private static let punctuation: [Character: String] = [
        "’": "'", "‘": "'", "“": "\"", "”": "\"", "–": "-", "—": "-", "…": "...",
    ]

    public static func ascii(_ text: String) -> String {
        var result = ""
        for character in text {
            if let latin = cyrillic[character] ?? punctuation[character] {
                result += latin
                continue
            }
            let base = String(character).decomposedStringWithCanonicalMapping.unicodeScalars
                .filter { $0.properties.generalCategory != .nonspacingMark }
            if base.isEmpty || base.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
                result += " "
            } else if base.allSatisfy({ (0x20...0x7E).contains($0.value) }) {
                result += String(String.UnicodeScalarView(base))
            } else {
                result += "?"
            }
        }
        return result
    }
}
