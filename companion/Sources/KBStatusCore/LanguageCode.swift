import Foundation

/// Turns an input source's language list (e.g. `["ru", "en"]`, `["zh-Hans"]`) into the short code
/// shown on the dongle.
public enum LanguageCode {
    /// First language, up to the first `-`, uppercased, at most 3 letters. Input sources with no
    /// language (emoji picker, handwriting) keep the previous code.
    public static func code(from languages: [String]?, previous: String) -> String {
        guard let first = languages?.first else { return previous }
        let base = first.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? ""
        return base.isEmpty ? previous : String(base.uppercased().prefix(3))
    }
}
