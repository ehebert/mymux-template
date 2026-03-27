import Foundation

/// Removes ANSI escape sequences from terminal output strings.
enum ANSIStripper {
    // Compiled once; covers color, cursor, erase, and charset sequences.
    private static let pattern = #"\x1B(\[[0-9;]*[mGKHJA-Za-z]|\(B|[cDEFHMRZ78=><])"#
    private static let regex = try! NSRegularExpression(pattern: pattern)

    static func strip(_ input: String) -> String {
        let range = NSRange(input.startIndex..., in: input)
        return regex.stringByReplacingMatches(in: input, range: range, withTemplate: "")
    }

    static func strip(bytes: [UInt8]) -> String {
        let raw = String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
        return strip(raw)
    }
}
