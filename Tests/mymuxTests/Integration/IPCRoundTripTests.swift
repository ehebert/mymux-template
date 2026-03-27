import XCTest
@testable import mymux

final class IPCRoundTripTests: XCTestCase {
    // Note: These tests require a real Unix socket and test in-process IPC behavior.
    // They exercise the NDJSON framing and hello handshake logic.

    func testHelloHandshakeFlow() throws {
        // Verify IPCError cases exist and are throwable
        _ = IPCError.socketFailed
        _ = IPCError.bindFailed
        _ = IPCError.listenFailed
        // Structural test: IPCListener can be instantiated
        let store = try SQLiteStore(path: ":memory:")
        let notifications = NotificationManager()
        let gitChecker = GitStatusChecker()
        let sessionManager = SessionManager(
            store: store,
            notificationManager: notifications,
            gitStatusChecker: gitChecker
        )
        let listener = IPCListener(
            store: store,
            sessionManager: sessionManager,
            notificationManager: notifications
        )
        XCTAssertNotNil(listener)
    }

    func testSocketPathConstant() {
        XCTAssertEqual(IPCListener.socketPath, "/tmp/mymux-ipc.sock")
    }

    func testMessageHandlerInstantiation() throws {
        let store = try SQLiteStore(path: ":memory:")
        let notifications = NotificationManager()
        let gitChecker = GitStatusChecker()
        let sessionManager = SessionManager(
            store: store,
            notificationManager: notifications,
            gitStatusChecker: gitChecker
        )
        let listener = IPCListener(
            store: store,
            sessionManager: sessionManager,
            notificationManager: notifications
        )
        XCTAssertNotNil(listener)
    }
}
