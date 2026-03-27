import XCTest
@testable import mymux

final class RingBufferTests: XCTestCase {
    func testBasicWrite() {
        var buf = RingBuffer()
        buf.write([1, 2, 3])
        XCTAssertEqual(buf.storedCount, 3)
        XCTAssertEqual(buf.trailing(3), [1, 2, 3])
    }

    func testTrailingFewerThanStored() {
        var buf = RingBuffer()
        buf.write([10, 20, 30, 40, 50])
        XCTAssertEqual(buf.trailing(3), [30, 40, 50])
    }

    func testWrapAround() {
        var buf = RingBuffer()
        // Fill to capacity
        let first = [UInt8](repeating: 0xAA, count: RingBuffer.capacity)
        buf.write(first)
        XCTAssertTrue(buf.isFull)

        // Write 10 more — should overwrite oldest
        let second = [UInt8](repeating: 0xBB, count: 10)
        buf.write(second)

        let tail = buf.trailing(10)
        XCTAssertEqual(tail, [UInt8](repeating: 0xBB, count: 10))
    }

    func testEmptyBuffer() {
        let buf = RingBuffer()
        XCTAssertTrue(buf.isEmpty)
        XCTAssertEqual(buf.trailing(10), [])
    }

    func testTrailingMoreThanStored() {
        var buf = RingBuffer()
        buf.write([1, 2])
        XCTAssertEqual(buf.trailing(100), [1, 2])
    }
}
