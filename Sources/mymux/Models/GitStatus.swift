import Foundation

/// Runtime-only git status for a console session. Not persisted.
struct GitStatus {
    var isDirty: Bool
    var linesAdded: Int
    var linesRemoved: Int
    var commitsAhead: Int
    var lastChecked: Date

    static let clean = GitStatus(
        isDirty: false, linesAdded: 0, linesRemoved: 0, commitsAhead: 0, lastChecked: Date()
    )
}
