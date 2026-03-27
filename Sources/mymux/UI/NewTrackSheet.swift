import AppKit

final class NewTrackSheet: NSViewController {
    var onCreate: ((WorkTrack) -> Void)?

    private let nameField = NSTextField()
    private let repoPathField = NSTextField()
    private let branchField = NSTextField()
    private let notesView = NSTextView()
    private let errorLabel = NSTextField(labelWithString: "")

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 280))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    // MARK: - Actions

    @objc private func create() {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else {
            errorLabel.stringValue = "Name is required."
            return
        }

        var repoPath: String? = repoPathField.stringValue.trimmingCharacters(in: .whitespaces)
        if repoPath?.isEmpty == true { repoPath = nil }

        var branch: String? = branchField.stringValue.trimmingCharacters(in: .whitespaces)
        if branch?.isEmpty == true { branch = nil }

        let notes = notesView.string.trimmingCharacters(in: .whitespaces)

        let track = WorkTrack(
            name: name,
            repoPath: repoPath,
            branch: branch,
            contextNotes: notes
        )
        dismiss(self)
        onCreate?(track)
    }

    @objc private func chooseRepo() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: view.window!) { response in
            if response == .OK, let url = panel.url {
                self.repoPathField.stringValue = url.path
            }
        }
    }

    @objc private func cancel() {
        dismiss(self)
    }

    // MARK: - UI Setup

    private func setupUI() {
        let grid = NSGridView()
        grid.translatesAutoresizingMaskIntoConstraints = false

        nameField.placeholderString = "e.g. Auth Refactor"
        repoPathField.placeholderString = "/path/to/repo (optional)"
        repoPathField.isEditable = false
        branchField.placeholderString = "main (optional)"

        let chooseBtn = NSButton(title: "Choose…", target: self, action: #selector(chooseRepo))
        let repoRow = NSStackView(views: [repoPathField, chooseBtn])
        repoRow.spacing = 6
        repoPathField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let scrolled = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 60))
        scrolled.documentView = notesView
        scrolled.hasVerticalScroller = true
        scrolled.borderType = .bezelBorder

        grid.addRow(with: [NSTextField(labelWithString: "Name *"), nameField])
        grid.addRow(with: [NSTextField(labelWithString: "Repository"), repoRow])
        grid.addRow(with: [NSTextField(labelWithString: "Branch"), branchField])
        grid.addRow(with: [NSTextField(labelWithString: "Notes"), scrolled])

        grid.column(at: 0).xPlacement = .trailing

        errorLabel.textColor = .systemRed
        errorLabel.font = .systemFont(ofSize: 11)

        let cancelBtn = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelBtn.keyEquivalent = "\u{1B}"
        let createBtn = NSButton(title: "Create", target: self, action: #selector(create))
        createBtn.keyEquivalent = "\r"
        createBtn.bezelStyle = .rounded
        (createBtn.cell as? NSButtonCell)?.setButtonType(.momentaryPushIn)

        let buttons = NSStackView(views: [cancelBtn, createBtn])
        buttons.spacing = 8

        let stack = NSStackView(views: [grid, errorLabel, buttons])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .trailing
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -20),
        ])
    }
}
