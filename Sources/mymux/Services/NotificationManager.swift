import AppKit
import UserNotifications

final class NotificationManager {
    enum Urgency: String {
        case low, normal, critical
    }

    private(set) var waitingCount: Int = 0
    private let lock = NSLock()

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func notifyWaiting(consoleName: String, trackName: String, sessionId: UUID) {
        // Log FIRST, then fire notification (Constitution Principle II)
        print("[NOTIFY] sessionId=\(sessionId) urgency=normal type=waiting console=\(consoleName)")
        incrementWaitingCount()
        fireNotification(
            title: "\(trackName): Session Waiting",
            body: "'\(consoleName)' is waiting for your input",
            identifier: sessionId.uuidString
        )
    }

    func notifyCustom(message: String, urgency: String, sessionId: UUID) {
        let level = Urgency(rawValue: urgency) ?? .normal
        print("[NOTIFY] sessionId=\(sessionId) urgency=\(urgency) message=\(message)")

        switch level {
        case .low:
            // Sidebar badge only — no OS notification
            break
        case .normal:
            fireNotification(title: "mymux", body: message, identifier: UUID().uuidString)
        case .critical:
            fireNotification(title: "mymux ⚠️", body: message, identifier: UUID().uuidString)
            DispatchQueue.main.async {
                NSApp.requestUserAttention(.criticalRequest)
            }
        }
    }

    func incrementWaitingCount() {
        lock.lock()
        waitingCount += 1
        let count = waitingCount
        lock.unlock()
        updateDockBadge(count)
    }

    func decrementWaitingCount() {
        lock.lock()
        waitingCount = max(0, waitingCount - 1)
        let count = waitingCount
        lock.unlock()
        updateDockBadge(count)
    }

    // MARK: - Private

    private func updateDockBadge(_ count: Int) {
        DispatchQueue.main.async {
            NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
        }
    }

    private func fireNotification(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("[NOTIFY_ERROR] error=\(error)")
            }
        }
    }
}
