import Foundation

/// Percent-encodes one path segment. Slashes in a list address must stay inside that segment.
public enum PiholePath {
    public static func segment(_ raw: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }

    public static func decoded(_ raw: String) -> String {
        raw.removingPercentEncoding ?? raw
    }
}
