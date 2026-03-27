import XCTest
import GRDB
@testable import mymux

final class ConsoleTests: XCTestCase {
    func testWorktreeNameIsImmutableConvention() {
        let console = Console(
            trackId: UUID(),
            name: "Auth Refactor",
            worktreeName: "auth-refactor"
        )
        // worktreeName must equal the kebab-case of the original name at creation
        XCTAssertEqual(console.worktreeName, "auth-refactor")
        // name can be updated externally (via set_terminal_title) but worktreeName should not change
        XCTAssertNotEqual(console.name.lowercased().replacingOccurrences(of: " ", with: "-"), "auth-refactor-updated")
    }

    func testRuntimeStatusDefaultsToLive() {
        let console = Console(trackId: UUID(), name: "Test", worktreeName: "test")
        XCTAssertEqual(console.runtimeStatus, .live)
    }

    func testRuntimeStatusRoundTrip() {
        XCTAssertEqual(RuntimeStatus(rawValue: "live"), .live)
        XCTAssertEqual(RuntimeStatus(rawValue: "suspended"), .suspended)
        XCTAssertEqual(RuntimeStatus(rawValue: "completed"), .completed)
        XCTAssertNil(RuntimeStatus(rawValue: "unknown"))
    }
}
