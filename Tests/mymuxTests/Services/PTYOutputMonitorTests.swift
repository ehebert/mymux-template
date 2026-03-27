import XCTest
@testable import mymux

final class PTYOutputMonitorTests: XCTestCase {
    func testTransitionToActiveOnBytes() {
        var statuses: [DisplayStatus] = []
        let monitor = PTYOutputMonitor(terminalId: UUID()) { status in
            statuses.append(status)
        }
        monitor.receivedBytes(Array("hello".utf8))
        XCTAssertTrue(statuses.contains { if case .active = $0 { return true }; return false })
        monitor.stop()
    }

    func testPromptDetectionWaiting() {
        let expectation = self.expectation(description: "waiting state")
        let monitor = PTYOutputMonitor(terminalId: UUID()) { status in
            if case .waiting = status { expectation.fulfill() }
        }
        // Feed a prompt pattern, then stop sending bytes
        monitor.receivedBytes(Array("> ".utf8))
        // Wait up to 3 seconds for the timer to fire and detect waiting
        waitForExpectations(timeout: 3.0)
        monitor.stop()
    }

    func testThinkingWithoutPrompt() {
        let expectation = self.expectation(description: "thinking state")
        let monitor = PTYOutputMonitor(terminalId: UUID()) { status in
            if case .thinking = status { expectation.fulfill() }
        }
        // Feed non-prompt content then silence
        monitor.receivedBytes(Array("Processing files...".utf8))
        waitForExpectations(timeout: 3.0)
        monitor.stop()
    }

    func testAllPromptPatternsDetected() {
        let patterns = ["> ", "❯ ", "$ ", "(y/n)", "[Y/n]", "Do you want to proceed", "Allow this?", "Press Enter"]
        for pattern in patterns {
            let stripped = ANSIStripper.strip(pattern)
            XCTAssertTrue(
                PTYOutputMonitor.matchesPromptPattern(stripped),
                "Pattern '\(pattern)' should be detected as prompt"
            )
        }
    }

    func testANSIStrippedBeforePromptMatch() {
        // A prompt hidden behind ANSI codes should still be detected
        let withAnsi = "\u{1B}[1;32mmymux\u{1B}[0m> "
        let stripped = ANSIStripper.strip(withAnsi)
        XCTAssertTrue(PTYOutputMonitor.matchesPromptPattern(stripped))
    }
}
