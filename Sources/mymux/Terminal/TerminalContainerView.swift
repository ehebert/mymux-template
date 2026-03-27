import AppKit
import SwiftTerm

final class TerminalContainerView: NSView {
    let terminalView: WorkshopTerminalView
    let monitor: PTYOutputMonitor
    let consoleId: UUID

    private(set) var displayStatus: DisplayStatus = .active
    var onStatusChange: ((DisplayStatus) -> Void)?

    // Use an indirect box so monitor can call back into us after super.init
    private class StatusBox {
        weak var container: TerminalContainerView?
    }

    init(consoleId: UUID) {
        self.consoleId = consoleId
        let box = StatusBox()

        let monitor = PTYOutputMonitor(terminalId: consoleId) { status in
            box.container?.handleStatusChange(status)
        }
        self.monitor = monitor
        self.terminalView = WorkshopTerminalView(frame: .zero)
        self.terminalView.outputMonitor = monitor

        super.init(frame: .zero)

        box.container = self

        addSubview(terminalView)
        terminalView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            terminalView.topAnchor.constraint(equalTo: topAnchor),
            terminalView.bottomAnchor.constraint(equalTo: bottomAnchor),
            terminalView.leadingAnchor.constraint(equalTo: leadingAnchor),
            terminalView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    func startProcess(command: String, args: [String], environment: [String: String] = [:]) {
        // SwiftTerm expects environment as ["KEY=VALUE"] array; nil uses its own defaults
        let merged = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        let envArray = merged.map { "\($0.key)=\($0.value)" }
        terminalView.startProcess(executable: command, args: args, environment: envArray)
    }

    func terminate() {
        print("[PROCESS_EXIT] sessionId=\(consoleId) ts=\(ISO8601DateFormatter().string(from: Date()))")
        terminalView.process?.terminate()
        monitor.stop()
    }

    private func handleStatusChange(_ status: DisplayStatus) {
        displayStatus = status
        onStatusChange?(status)
    }
}
