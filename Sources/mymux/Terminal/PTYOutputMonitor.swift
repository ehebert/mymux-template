import Foundation

final class PTYOutputMonitor {
    let terminalId: UUID
    private var ringBuffer = RingBuffer()
    private var lastOutputTimestamp = Date()
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "mymux.pty-monitor", qos: .userInteractive)
    private(set) var currentStatus: DisplayStatus = .active
    private let onStateChange: (DisplayStatus) -> Void

    // Silence threshold before transitioning away from .active
    private static let silenceThreshold: TimeInterval = 1.0
    // Trailing bytes to examine for prompt detection
    private static let trailingByteCount = 512

    // Compiled prompt patterns per contracts/session-state-machine.md
    static let promptPatterns: [NSRegularExpression] = {
        let patterns = [
            #">\s*$"#,
            #"❯\s*$"#,
            #"\$\s*$"#,
            #"\(y/n\)\s*$"#,
            #"\[Y/n\]\s*$"#,
            #"Do you want to"#,
            #"Allow .+\?"#,
            #"Press Enter"#,
        ]
        return patterns.compactMap {
            try? NSRegularExpression(pattern: $0, options: [.caseInsensitive])
        }
    }()

    init(terminalId: UUID, onStateChange: @escaping (DisplayStatus) -> Void) {
        self.terminalId = terminalId
        self.onStateChange = onStateChange
        startTimer()
    }

    deinit { stop() }

    func receivedBytes(_ bytes: [UInt8]) {
        queue.async { [weak self] in
            self?.ringBuffer.write(bytes)
            self?.lastOutputTimestamp = Date()
            self?.emit(.active)
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    // MARK: - Internal

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.5, repeating: 0.5)
        t.setEventHandler { [weak self] in self?.evaluate() }
        t.resume()
        timer = t
    }

    private func evaluate() {
        let silence = Date().timeIntervalSince(lastOutputTimestamp)
        guard silence > Self.silenceThreshold else { return }

        let bytes = ringBuffer.trailing(Self.trailingByteCount)
        let text = ANSIStripper.strip(bytes: bytes)

        if Self.matchesPromptPattern(text) {
            print("[PROMPT_DETECTED] sessionId=\(terminalId) ts=\(ISO8601DateFormatter().string(from: Date()))")
            emit(.waiting)
        } else {
            emit(.thinking)
        }
    }

    private func emit(_ status: DisplayStatus) {
        guard !statusesEqual(currentStatus, status) else { return }
        let prev = currentStatus
        currentStatus = status
        let ts = ISO8601DateFormatter().string(from: Date())
        print("[STATE_CHANGE] sessionId=\(terminalId) from=\(prev) to=\(status) ts=\(ts)")
        DispatchQueue.main.async { self.onStateChange(status) }
    }

    // MARK: - Public for testing

    static func matchesPromptPattern(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return promptPatterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }

    // MARK: - Private helpers

    private func statusesEqual(_ a: DisplayStatus, _ b: DisplayStatus) -> Bool {
        switch (a, b) {
        case (.active, .active), (.thinking, .thinking),
             (.waiting, .waiting), (.suspended, .suspended), (.completed, .completed):
            return true
        default:
            return false
        }
    }
}
