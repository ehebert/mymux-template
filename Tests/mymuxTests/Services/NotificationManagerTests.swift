import XCTest
@testable import mymux

final class NotificationManagerTests: XCTestCase {
    func testWaitingCountTracking() {
        let manager = NotificationManager()
        // Badge count starts at 0
        XCTAssertEqual(manager.waitingCount, 0)
        manager.incrementWaitingCount()
        XCTAssertEqual(manager.waitingCount, 1)
        manager.incrementWaitingCount()
        XCTAssertEqual(manager.waitingCount, 2)
        manager.decrementWaitingCount()
        XCTAssertEqual(manager.waitingCount, 1)
        manager.decrementWaitingCount()
        XCTAssertEqual(manager.waitingCount, 0)
        // Should not go negative
        manager.decrementWaitingCount()
        XCTAssertEqual(manager.waitingCount, 0)
    }

    func testUrgencyMapping() {
        // Verify urgency string parsing (does not test actual UNUserNotificationCenter)
        XCTAssertEqual(NotificationManager.Urgency(rawValue: "low"), .low)
        XCTAssertEqual(NotificationManager.Urgency(rawValue: "normal"), .normal)
        XCTAssertEqual(NotificationManager.Urgency(rawValue: "critical"), .critical)
        XCTAssertNil(NotificationManager.Urgency(rawValue: "unknown"))
    }
}
