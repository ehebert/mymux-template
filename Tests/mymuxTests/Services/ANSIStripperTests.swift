import XCTest
@testable import mymux

final class ANSIStripperTests: XCTestCase {
    func testColorCode() {
        let input = "\u{1B}[31mHello\u{1B}[0m"
        XCTAssertEqual(ANSIStripper.strip(input), "Hello")
    }

    func testCursorMove() {
        let input = "\u{1B}[2J\u{1B}[H"
        XCTAssertEqual(ANSIStripper.strip(input), "")
    }

    func testChainedSequences() {
        let input = "\u{1B}[1m\u{1B}[32mBold Green\u{1B}[0m"
        XCTAssertEqual(ANSIStripper.strip(input), "Bold Green")
    }

    func testPlainTextPassthrough() {
        let input = "Hello, world! > "
        XCTAssertEqual(ANSIStripper.strip(input), input)
    }

    func testPromptAfterEscape() {
        let input = "\u{1B}[1;32mmymux\u{1B}[0m> "
        XCTAssertEqual(ANSIStripper.strip(input), "mymux> ")
    }

    func testBytesConversion() {
        let bytes = Array("Hello\u{1B}[0m".utf8)
        XCTAssertEqual(ANSIStripper.strip(bytes: bytes), "Hello")
    }
}
