import Foundation

final class IPCListener {
    static let socketPath = "/tmp/mymux-ipc.sock"

    private let store: SQLiteStore
    private let sessionManager: SessionManager
    private let notificationManager: NotificationManager
    private var serverFD: Int32 = -1
    private var clientSources: [Int32: DispatchSourceRead] = [:]
    private var terminalConnections: [UUID: Int32] = [:]  // terminalId → fd
    private var lineBuffers: [Int32: String] = [:]
    private let queue = DispatchQueue(label: "mymux.ipc", qos: .userInitiated)
    private lazy var handler = IPCMessageHandler(
        store: store,
        sessionManager: sessionManager,
        notificationManager: notificationManager,
        listener: self
    )

    init(store: SQLiteStore, sessionManager: SessionManager, notificationManager: NotificationManager) {
        self.store = store
        self.sessionManager = sessionManager
        self.notificationManager = notificationManager
    }

    func start() throws {
        // Remove stale socket
        unlink(Self.socketPath)

        serverFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard serverFD >= 0 else { throw IPCError.socketFailed }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            Self.socketPath.withCString { src in
                ptr.withMemoryRebound(to: CChar.self, capacity: 108) { dst in
                    _ = strcpy(dst, src)
                }
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saddr in
                bind(serverFD, saddr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else { throw IPCError.bindFailed }
        guard listen(serverFD, 10) == 0 else { throw IPCError.listenFailed }

        let source = DispatchSource.makeReadSource(fileDescriptor: serverFD, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptConnection() }
        source.resume()

        print("[IPC_LISTEN] path=\(Self.socketPath)")
    }

    func stop() {
        clientSources.values.forEach { $0.cancel() }
        clientSources.removeAll()
        if serverFD >= 0 { close(serverFD) }
        unlink(Self.socketPath)
    }

    func send(data: Data, to fd: Int32) {
        queue.async {
            _ = data.withUnsafeBytes { ptr in
                Foundation.send(fd, ptr.baseAddress!, data.count, 0)
            }
        }
    }

    func send(json: [String: Any], to terminalId: UUID) {
        guard let fd = terminalConnections[terminalId],
              let data = try? JSONSerialization.data(withJSONObject: json),
              var line = String(data: data, encoding: .utf8)
        else { return }
        line += "\n"
        send(data: Data(line.utf8), to: fd)
    }

    func fd(for terminalId: UUID) -> Int32? {
        terminalConnections[terminalId]
    }

    // MARK: - Private

    private func acceptConnection() {
        let clientFD = accept(serverFD, nil, nil)
        guard clientFD >= 0 else { return }
        lineBuffers[clientFD] = ""

        let source = DispatchSource.makeReadSource(fileDescriptor: clientFD, queue: queue)
        source.setEventHandler { [weak self] in self?.readData(from: clientFD) }
        source.setCancelHandler { close(clientFD) }
        source.resume()
        clientSources[clientFD] = source

        // 5-second hello timeout
        queue.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.terminalConnections.values.contains(clientFD) == false else { return }
            self.disconnect(fd: clientFD)
        }

        print("[IPC_CONNECT] fd=\(clientFD)")
    }

    private func readData(from fd: Int32) {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = read(fd, &buf, buf.count)
        guard n > 0 else {
            let terminalId = terminalConnections.first(where: { $0.value == fd })?.key
            if let id = terminalId { print("[IPC_DISCONNECT] terminalId=\(id)") }
            disconnect(fd: fd)
            return
        }

        let chunk = String(bytes: buf.prefix(n), encoding: .utf8) ?? ""
        lineBuffers[fd, default: ""] += chunk

        while let range = lineBuffers[fd]?.range(of: "\n") {
            let line = String(lineBuffers[fd]![..<range.lowerBound])
            lineBuffers[fd]!.removeSubrange(...range.lowerBound)
            processLine(line, from: fd)
        }
    }

    private func processLine(_ line: String, from fd: Int32) {
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            print("[IPC_ERROR] fd=\(fd) malformed JSON")
            return
        }

        let type = json["type"] as? String ?? ""
        print("[IPC_MSG] fd=\(fd) type=\(type)")

        if type == "hello" {
            handleHello(json: json, fd: fd)
        } else if let terminalId = terminalConnections.first(where: { $0.value == fd })?.key {
            handler.handle(message: json, from: terminalId)
        } else {
            print("[IPC_WARN] fd=\(fd) message before hello")
        }
    }

    private func handleHello(json: [String: Any], fd: Int32) {
        guard let idStr = json["terminal_id"] as? String,
              let terminalId = UUID(uuidString: idStr)
        else {
            let ack = ["type": "hello_ack", "status": "error", "message": "invalid terminal_id"]
            sendJSON(ack, to: fd)
            return
        }

        terminalConnections[terminalId] = fd
        let ack: [String: Any] = ["type": "hello_ack", "status": "ok"]
        sendJSON(ack, to: fd)
        print("[IPC_HELLO] terminalId=\(terminalId)")
    }

    private func sendJSON(_ json: [String: Any], to fd: Int32) {
        guard let data = try? JSONSerialization.data(withJSONObject: json),
              var line = String(data: data, encoding: .utf8)
        else { return }
        line += "\n"
        send(data: Data(line.utf8), to: fd)
    }

    private func disconnect(fd: Int32) {
        clientSources[fd]?.cancel()
        clientSources.removeValue(forKey: fd)
        lineBuffers.removeValue(forKey: fd)
        terminalConnections = terminalConnections.filter { $0.value != fd }
    }
}

enum IPCError: Error {
    case socketFailed, bindFailed, listenFailed
}
