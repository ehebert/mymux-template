import AppKit

final class IPCMessageHandler {
    private let store: SQLiteStore
    private let sessionManager: SessionManager
    private let notificationManager: NotificationManager
    private weak var listener: IPCListener?

    // Queue for request_user_input dialogs (FIFO)
    private var inputQueue: [(terminalId: UUID, reqId: String, question: String, options: [String]?)] = []
    private var isShowingDialog = false

    init(
        store: SQLiteStore,
        sessionManager: SessionManager,
        notificationManager: NotificationManager,
        listener: IPCListener
    ) {
        self.store = store
        self.sessionManager = sessionManager
        self.notificationManager = notificationManager
        self.listener = listener
    }

    func handle(message: [String: Any], from terminalId: UUID) {
        let type = message["type"] as? String ?? ""
        let reqId = message["req_id"] as? String ?? UUID().uuidString
        print("[IPC_MSG] terminalId=\(terminalId) type=\(type) reqId=\(reqId)")

        DispatchQueue.main.async { [weak self] in
            self?.dispatch(type: type, message: message, reqId: reqId, terminalId: terminalId)
        }
    }

    // MARK: - Testing hooks

    /// Pre-set isShowingDialog so dequeueNextInputRequest won't pop and call runModal.
    func simulateDialogAlreadyShowing() { isShowingDialog = true }

    /// Enqueue a request_user_input payload directly, bypassing DispatchQueue.main indirection.
    func enqueueForTesting(question: String, options: [String]?, terminalId: UUID, reqId: String = UUID().uuidString) {
        guard options == nil || (options!.count >= 1 && options!.count <= 3) else { return }
        inputQueue.append((terminalId: terminalId, reqId: reqId, question: question, options: options))
        dequeueNextInputRequest()
    }

    var inputQueueCount: Int { inputQueue.count }
    var isShowingDialogForTesting: Bool { isShowingDialog }
    var pendingQueueQuestions: [String] { inputQueue.map { $0.question } }

    // MARK: - Dispatch

    private func dispatch(type: String, message: [String: Any], reqId: String, terminalId: UUID) {
        switch type {
        case "set_working_directory":
            handleSetWorkingDirectory(message: message, reqId: reqId, terminalId: terminalId)
        case "log_activity":
            handleLogActivity(message: message, reqId: reqId, terminalId: terminalId)
        case "set_terminal_title":
            handleSetTerminalTitle(message: message, reqId: reqId, terminalId: terminalId)
        case "notify_user":
            handleNotifyUser(message: message, reqId: reqId, terminalId: terminalId)
        case "request_user_input":
            handleRequestUserInput(message: message, reqId: reqId, terminalId: terminalId)
        default:
            print("[IPC_WARN] terminalId=\(terminalId) unknown type=\(type)")
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: "unknown message type")
        }
    }

    // MARK: - Handlers

    private func handleSetWorkingDirectory(message: [String: Any], reqId: String, terminalId: UUID) {
        guard let path = message["path"] as? String, path.hasPrefix("/") else {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: "path must be absolute")
            return
        }
        sessionManager.setWorkingDirectory(path, for: terminalId)
        sendAck(reqId: reqId, terminalId: terminalId)
    }

    private func handleLogActivity(message: [String: Any], reqId: String, terminalId: UUID) {
        guard var text = message["message"] as? String, !text.isEmpty else {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: "message required")
            return
        }
        if text.count > 1000 { text = String(text.prefix(1000)) + "…" }

        let entry = ActivityLogEntry(terminalId: terminalId, message: text)
        do {
            try store.insertActivityLog(entry)
            sendAck(reqId: reqId, terminalId: terminalId)
        } catch {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: error.localizedDescription)
        }
    }

    private func handleSetTerminalTitle(message: [String: Any], reqId: String, terminalId: UUID) {
        guard let title = message["title"] as? String, !title.isEmpty else {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: "title required")
            return
        }
        do {
            try store.updateConsoleName(title, for: terminalId)
            NotificationCenter.default.post(name: .consoleStatusChanged, object: nil,
                userInfo: ["consoleId": terminalId, "nameUpdated": true])
            sendAck(reqId: reqId, terminalId: terminalId)
        } catch {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: error.localizedDescription)
        }
    }

    private func handleNotifyUser(message: [String: Any], reqId: String, terminalId: UUID) {
        let text = message["message"] as? String ?? ""
        let urgency = message["urgency"] as? String ?? "normal"
        // Log FIRST, then fire (Constitution Principle II)
        print("[NOTIFY] sessionId=\(terminalId) urgency=\(urgency) message=\(text)")
        notificationManager.notifyCustom(message: text, urgency: urgency, sessionId: terminalId)
        sendAck(reqId: reqId, terminalId: terminalId)
    }

    private func handleRequestUserInput(message: [String: Any], reqId: String, terminalId: UUID) {
        let question = message["question"] as? String ?? ""
        let options = message["options"] as? [String]

        guard options == nil || (options!.count >= 1 && options!.count <= 3) else {
            sendAck(reqId: reqId, terminalId: terminalId, status: "error", message: "options must have 1-3 items")
            return
        }

        print("[USER_INPUT_REQUEST] sessionId=\(terminalId) reqId=\(reqId) hasOptions=\(options != nil)")
        inputQueue.append((terminalId: terminalId, reqId: reqId, question: question, options: options))
        dequeueNextInputRequest()
    }

    // MARK: - Input dialog queue

    private func dequeueNextInputRequest() {
        guard !isShowingDialog, !inputQueue.isEmpty else { return }
        isShowingDialog = true
        let request = inputQueue.removeFirst()
        presentInputDialog(request)
    }

    private func presentInputDialog(
        _ request: (terminalId: UUID, reqId: String, question: String, options: [String]?)
    ) {
        let alert = NSAlert()
        alert.messageText = request.question
        alert.alertStyle = .informational

        var textField: NSTextField?
        if let opts = request.options {
            opts.forEach { alert.addButton(withTitle: $0) }
        } else {
            let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
            tf.placeholderString = "Your response…"
            alert.accessoryView = tf
            textField = tf
            alert.addButton(withTitle: "Submit")
            alert.addButton(withTitle: "Cancel")
        }

        // 5-minute timeout
        let timeoutItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.finishInputRequest(request, response: nil, timedOut: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: timeoutItem)

        let response = alert.runModal()
        timeoutItem.cancel()

        var result: String?
        if let opts = request.options {
            let idx = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            if idx >= 0 && idx < opts.count { result = opts[idx] }
        } else {
            if response == .alertFirstButtonReturn {
                result = textField?.stringValue
            }
        }

        finishInputRequest(request, response: result, timedOut: false)
    }

    private func finishInputRequest(
        _ request: (terminalId: UUID, reqId: String, question: String, options: [String]?),
        response: String?,
        timedOut: Bool
    ) {
        isShowingDialog = false

        let status: String
        let body: [String: Any]
        if timedOut {
            status = "error"
            body = ["type": "input_response", "req_id": request.reqId,
                    "status": "error", "message": "Request timed out after 5 minutes"]
            print("[USER_INPUT_RESPONSE] sessionId=\(request.terminalId) reqId=\(request.reqId) status=timeout")
        } else if let r = response {
            status = "ok"
            body = ["type": "input_response", "req_id": request.reqId, "status": "ok", "response": r]
            print("[USER_INPUT_RESPONSE] sessionId=\(request.terminalId) reqId=\(request.reqId) status=ok")
        } else {
            status = "error"
            body = ["type": "input_response", "req_id": request.reqId,
                    "status": "error", "message": "Dialog dismissed by user"]
            print("[USER_INPUT_RESPONSE] sessionId=\(request.terminalId) reqId=\(request.reqId) status=dismissed")
        }

        listener?.send(json: body, to: request.terminalId)
        DispatchQueue.main.async { self.dequeueNextInputRequest() }
    }

    // MARK: - Helpers

    private func sendAck(reqId: String, terminalId: UUID, status: String = "ok", message: String? = nil) {
        var body: [String: Any] = ["type": "ack", "req_id": reqId, "status": status]
        if let msg = message { body["message"] = msg }
        print("[IPC_RESPONSE] terminalId=\(terminalId) reqId=\(reqId) status=\(status)")
        listener?.send(json: body, to: terminalId)
    }
}
