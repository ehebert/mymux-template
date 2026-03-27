import AppKit
import GRDB

final class ActivityPanelViewController: NSViewController {
    private let store: SQLiteStore
    private var focusedTerminalId: UUID?
    private var entries: [ActivityLogEntry] = []
    private var observation: AnyDatabaseCancellable?
    private var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private var emptyLabel: NSTextField!

    init(store: SQLiteStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        tableView = NSTableView()
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        col.isEditable = false
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowSizeStyle = .custom
        tableView.usesAutomaticRowHeights = true

        scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true

        emptyLabel = NSTextField(labelWithString: "Select a console to see activity")
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(scrollView)
        container.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        view = container
    }

    func setFocusedTerminal(_ id: UUID?) {
        focusedTerminalId = id
        observation?.cancel()
        observation = nil
        entries = []
        tableView.reloadData()

        if let id {
            emptyLabel.stringValue = "No activity logged yet"
            scrollView.isHidden = false

            observation = store.observeActivityLog(for: id).start(
                in: store.pool,
                scheduling: .async(onQueue: .main),
                onError: { error in print("[DB_ERROR] activity observation: \(error)") },
                onChange: { [weak self] newEntries in
                    self?.entries = newEntries
                    self?.tableView.reloadData()
                    if !newEntries.isEmpty {
                        self?.tableView.scrollRowToVisible(newEntries.count - 1)
                    }
                }
            )
        } else {
            emptyLabel.stringValue = "Select a console to see activity"
            scrollView.isHidden = true
        }
    }
}

// MARK: - Table data source / delegate

extension ActivityPanelViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let time = formatter.string(from: entry.createdAt)

        let timeLabel = NSTextField(labelWithString: time)
        timeLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        timeLabel.textColor = .secondaryLabelColor
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)

        let msgLabel = NSTextField(labelWithString: entry.message)
        msgLabel.font = .systemFont(ofSize: 12)
        msgLabel.lineBreakMode = .byWordWrapping
        msgLabel.maximumNumberOfLines = 0

        let stack = NSStackView(views: [timeLabel, msgLabel])
        stack.spacing = 8
        stack.alignment = .top
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
        return stack
    }
}
