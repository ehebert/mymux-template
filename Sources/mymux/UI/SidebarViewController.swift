import AppKit
import GRDB

final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private let store: SQLiteStore
    private let sessionManager: SessionManager

    var onConsoleSelected: ((Console?) -> Void)?

    private var tracks: [WorkTrack] = []
    private var consolesByTrack: [UUID: [Console]] = [:]
    private var statusByConsole: [UUID: DisplayStatus] = [:]
    private var tracksObservation: AnyDatabaseCancellable?
    private var outlineView: NSOutlineView!
    private var scrollView: NSScrollView!

    init(store: SQLiteStore, sessionManager: SessionManager) {
        self.store = store
        self.sessionManager = sessionManager
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        outlineView = NSOutlineView()
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.headerView = nil
        outlineView.rowSizeStyle = .default
        outlineView.indentationPerLevel = 16

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        col.isEditable = false
        outlineView.addTableColumn(col)
        outlineView.outlineTableColumn = col
        outlineView.menu = buildContextMenu()

        scrollView = NSScrollView()
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        view = scrollView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        observeTracks()
        subscribeToStatusChanges()
    }

    // MARK: - Data loading

    private func observeTracks() {
        tracksObservation = store.observeTracks().start(
            in: store.pool,
            scheduling: .async(onQueue: .main),
            onError: { error in print("[DB_ERROR] observation error: \(error)") },
            onChange: { [weak self] tracks in
                self?.tracks = tracks
                self?.reloadConsoles()
            }
        )
    }

    private func reloadConsoles() {
        for track in tracks {
            do {
                consolesByTrack[track.id] = try store.fetchConsoles(for: track.id)
            } catch {
                print("[DB_ERROR] fetchConsoles trackId=\(track.id) error=\(error)")
            }
        }
        outlineView.reloadData()
        tracks.forEach { outlineView.expandItem($0) }
    }

    private func subscribeToStatusChanges() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(consoleStatusChanged(_:)),
            name: .consoleStatusChanged,
            object: nil
        )
    }

    @objc private func consoleStatusChanged(_ note: Notification) {
        guard let id = note.userInfo?["consoleId"] as? UUID,
              let status = note.userInfo?["status"] as? DisplayStatus else { return }
        statusByConsole[id] = status
        outlineView.reloadData()
    }

    // MARK: - Actions

    @objc private func addTrack() {
        let sheet = NewTrackSheet()
        sheet.onCreate = { [weak self] track in
            do {
                try self?.store.insertTrack(track)
            } catch {
                print("[DB_ERROR] insertTrack: \(error)")
            }
        }
        presentAsSheet(sheet)
    }

    private func addConsole(to track: WorkTrack) {
        let name = "Console \((consolesByTrack[track.id]?.count ?? 0) + 1)"
        let console = Console(
            trackId: track.id,
            name: name,
            worktreeName: name.toKebabCase()
        )
        do {
            try store.insertConsole(console)
            try sessionManager.spawnSession(for: console, track: track)
        } catch {
            print("[SESSION_ERROR] spawnSession: \(error)")
        }
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil { return tracks.count }
        if let track = item as? WorkTrack { return consolesByTrack[track.id]?.count ?? 0 }
        return 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item == nil { return tracks[index] }
        let track = item as! WorkTrack
        return consolesByTrack[track.id]![index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        item is WorkTrack
    }

    // MARK: - NSOutlineViewDelegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        if let track = item as? WorkTrack {
            return trackCellView(for: track)
        } else if let console = item as? Console {
            return consoleCellView(for: console)
        }
        return nil
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0 else { onConsoleSelected?(nil); return }
        let item = outlineView.item(atRow: row)
        if let console = item as? Console {
            onConsoleSelected?(console)
        } else {
            onConsoleSelected?(nil)
        }
    }

    // MARK: - Cell builders

    private func trackCellView(for track: WorkTrack) -> NSView {
        let cell = NSView()
        cell.identifier = NSUserInterfaceItemIdentifier("track")

        let label = NSTextField(labelWithString: track.name)
        label.font = .systemFont(ofSize: 12, weight: .semibold)

        let addBtn = NSButton(title: "+", target: nil, action: nil)
        addBtn.bezelStyle = .inline
        addBtn.toolTip = "Add console"
        let capturedTrack = track
        addBtn.target = self
        addBtn.action = #selector(addConsoleButtonClicked(_:))
        addBtn.tag = tracks.firstIndex(where: { $0.id == track.id }) ?? 0

        // Waiting badge count
        let waitingCount = (consolesByTrack[track.id] ?? []).filter {
            if case .waiting = statusByConsole[$0.id] { return true }; return false
        }.count

        let stack = NSStackView(views: waitingCount > 0
            ? [label, badge(count: waitingCount), NSView(), addBtn]
            : [label, NSView(), addBtn])
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    @objc private func addConsoleButtonClicked(_ sender: NSButton) {
        let idx = sender.tag
        guard idx < tracks.count else { return }
        addConsole(to: tracks[idx])
    }

    private func consoleCellView(for console: Console) -> NSView {
        let cell = NSView()
        let dot = StatusDotView()
        dot.status = statusByConsole[console.id] ?? (console.runtimeStatus == .suspended ? .suspended : .active)
        dot.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: console.name)
        label.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [dot, label])
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(stack)
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    private func badge(count: Int) -> NSTextField {
        let tf = NSTextField(labelWithString: "(\(count))")
        tf.textColor = .systemOrange
        tf.font = .systemFont(ofSize: 11, weight: .semibold)
        return tf
    }

    // MARK: - Context Menu

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "New Console", action: #selector(menuAddConsole(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Delete Console", action: #selector(menuDeleteConsole(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Delete Track", action: #selector(menuDeleteTrack(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Restart", action: #selector(menuRestartConsole(_:)), keyEquivalent: ""))
        return menu
    }

    @objc private func menuAddConsole(_ sender: Any) {
        let row = outlineView.clickedRow
        guard row >= 0 else { return }
        let item = outlineView.item(atRow: row)
        let track: WorkTrack?
        if let t = item as? WorkTrack { track = t }
        else if let c = item as? Console { track = tracks.first(where: { $0.id == c.trackId }) }
        else { track = nil }
        if let t = track { addConsole(to: t) }
    }

    @objc private func menuDeleteConsole(_ sender: Any) {
        let row = outlineView.clickedRow
        guard row >= 0, let console = outlineView.item(atRow: row) as? Console else { return }
        let alert = NSAlert()
        alert.messageText = "Delete '\(console.name)'?"
        alert.informativeText = "This will terminate the session and remove it permanently."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            sessionManager.removeSession(id: console.id)
        }
    }

    @objc private func menuDeleteTrack(_ sender: Any) {
        let row = outlineView.clickedRow
        guard row >= 0, let track = outlineView.item(atRow: row) as? WorkTrack else { return }
        let count = consolesByTrack[track.id]?.count ?? 0
        let alert = NSAlert()
        alert.messageText = "Delete '\(track.name)'?"
        alert.informativeText = "This will delete the track and \(count) console(s)."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn {
            (consolesByTrack[track.id] ?? []).forEach { sessionManager.removeSession(id: $0.id) }
            do {
                try store.deleteTrack(id: track.id)
            } catch {
                print("[DB_ERROR] deleteTrack id=\(track.id) error=\(error)")
            }
        }
    }

    @objc private func menuRestartConsole(_ sender: Any) {
        let row = outlineView.clickedRow
        guard row >= 0, let console = outlineView.item(atRow: row) as? Console,
              console.runtimeStatus == .suspended,
              let track = tracks.first(where: { $0.id == console.trackId })
        else { return }
        do {
            try sessionManager.restartSession(console: console, track: track)
        } catch {
            print("[SESSION_ERROR] restartSession consoleId=\(console.id) error=\(error)")
        }
    }

    // MARK: - Drag and drop

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        guard let console = item as? Console else { return nil }
        let item = NSPasteboardItem()
        item.setString(console.id.uuidString, forType: .string)
        return item
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        validateDrop info: NSDraggingInfo,
        proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        item is WorkTrack ? .move : []
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        acceptDrop info: NSDraggingInfo,
        item: Any?,
        childIndex index: Int
    ) -> Bool {
        guard let track = item as? WorkTrack,
              let idStr = info.draggingPasteboard.string(forType: .string),
              let id = UUID(uuidString: idStr)
        else { return false }
        do {
            try store.updateConsoleTrack(track.id, for: id)
        } catch {
            print("[DB_ERROR] updateConsoleTrack id=\(id) trackId=\(track.id) error=\(error)")
            return false
        }
        return true
    }
}
