import Foundation

/// Fixed-capacity circular byte buffer. Overwrites oldest bytes when full.
struct RingBuffer {
    static let capacity = 4096

    private var storage: [UInt8]
    private var writeIndex: Int = 0
    private var count: Int = 0

    init() {
        storage = [UInt8](repeating: 0, count: RingBuffer.capacity)
    }

    mutating func write(_ bytes: [UInt8]) {
        for byte in bytes {
            storage[writeIndex] = byte
            writeIndex = (writeIndex + 1) % RingBuffer.capacity
            if count < RingBuffer.capacity {
                count += 1
            }
        }
    }

    /// Returns the last `n` bytes (or all stored bytes if fewer than n are available).
    func trailing(_ n: Int) -> [UInt8] {
        let take = min(n, count)
        guard take > 0 else { return [] }

        var result = [UInt8](repeating: 0, count: take)
        let startIndex = (writeIndex - take + RingBuffer.capacity) % RingBuffer.capacity

        for i in 0..<take {
            result[i] = storage[(startIndex + i) % RingBuffer.capacity]
        }
        return result
    }

    var isEmpty: Bool { count == 0 }
    var isFull: Bool { count == RingBuffer.capacity }
    var storedCount: Int { count }
}
