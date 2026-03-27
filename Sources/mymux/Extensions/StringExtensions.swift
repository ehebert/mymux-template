import Foundation

extension String {
    /// Converts a display name to a kebab-case worktree identifier.
    /// "Auth Refactor" → "auth-refactor"
    func toKebabCase() -> String {
        lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined(separator: "-")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-")).inverted)
            .joined()
            .components(separatedBy: "-")
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}
