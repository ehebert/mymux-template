import XCTest
@testable import mymux

/// Validates FIFO ordering and single-dialog enforcement for request_user_input.
/// Dialog presentation (NSAlert.runModal) is bypassed via simulateDialogAlreadyShowing()
/// so these tests run headlessly without blocking on a run loop.
final class RequestUserInputQueueTests: XCTestCase {
    var store: SQLiteStore!
    var handler: IPCMessageHandler!

    override func setUpWithError() throws {
        store = try SQLiteStore(path: ":memory:")
        let notificationManager = NotificationManager()
        let sessionManager = SessionManager(
            store: store,
            notificationManager: notificationManager,
            gitStatusChecker: GitStatusChecker()
        )
        let listener = IPCListener(
            store: store,
            sessionManager: sessionManager,
            notificationManager: notificationManager
        )
        handler = IPCMessageHandler(
            store: store,
            sessionManager: sessionManager,
            notificationManager: notificationManager,
            listener: listener
        )
        // Prevent NSAlert from being shown during tests
        handler.simulateDialogAlreadyShowing()
    }

    func testSingleRequestEnqueued() {
        let id = UUID()
        handler.enqueueForTesting(question: "Are you sure?", options: ["Yes", "No"], terminalId: id)
        XCTAssertEqual(handler.inputQueueCount, 1)
    }

    func testFIFOOrderingOfThreeRequests() {
        let id = UUID()
        handler.enqueueForTesting(question: "First?", options: nil, terminalId: id)
        handler.enqueueForTesting(question: "Second?", options: nil, terminalId: id)
        handler.enqueueForTesting(question: "Third?", options: nil, terminalId: id)

        XCTAssertEqual(handler.inputQueueCount, 3)
        XCTAssertEqual(handler.pendingQueueQuestions, ["First?", "Second?", "Third?"])
    }

    func testOptionsValidationRejectsMoreThanThree() {
        // 4 options is invalid — enqueueForTesting should not add it
        handler.enqueueForTesting(question: "Pick", options: ["A", "B", "C", "D"], terminalId: UUID())
        XCTAssertEqual(handler.inputQueueCount, 0)
    }

    func testOptionsValidationAcceptsOneToThree() {
        let id = UUID()
        handler.enqueueForTesting(question: "Q1", options: ["Only"], terminalId: id)
        handler.enqueueForTesting(question: "Q2", options: ["A", "B", "C"], terminalId: id)
        XCTAssertEqual(handler.inputQueueCount, 2)
    }

    func testFreeTextRequestEnqueued() {
        handler.enqueueForTesting(question: "What is your name?", options: nil, terminalId: UUID())
        XCTAssertEqual(handler.inputQueueCount, 1)
    }
}
