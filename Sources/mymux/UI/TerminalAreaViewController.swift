import AppKit

final class TerminalAreaViewController: NSViewController {
    private let sessionManager: SessionManager
    private var currentConsole: Console?
    private var currentTrack: WorkTrack?
    private var contentView: NSView?
    private var shellPanel: ShellTerminalPanelView?
    private var splitView: NSSplitView!
    private var terminalContainerBox: NSView!
    private var shellPanelVisible = false

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        splitView = NSSplitView()
        splitView.isVertical = false
        splitView.dividerStyle = .thin

        terminalContainerBox = NSView()
        splitView.addArrangedSubview(terminalContainerBox)

        view = splitView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        showEmptyState()
        setupToolbar()
    }

    // MARK: - Public API

    func showConsole(_ console: Console?) {
        guard let console else { showEmptyState(); return }
        currentConsole = console

        clearContent()

        if console.runtimeStatus == .suspended {
            showSuspended(console: console)
        } else if let container = sessionManager.terminalViews[console.id] {
            embed(container)
        } else {
            showEmptyState()
        }
    }

    // MARK: - Content helpers

    private func showEmptyState() {
        let label = NSTextField(labelWithString: "Create a track and add a console to get started")
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        let wrapper = NSView()
        label.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        setContent(wrapper)
    }

    private func showSuspended(console: Console) {
        let suspended = SuspendedSessionView(consoleName: console.name)
        suspended.onRestart = { [weak self] in
            self?.handleRestart(console: console)
        }
        setContent(suspended)
    }

    private func handleRestart(console: Console) {
        // Fetch track and restart
        // In a full implementation, the store would be injected here
        print("[UI] Restart requested for console: \(console.id)")
    }

    private func embed(_ container: TerminalContainerView) {
        container.translatesAutoresizingMaskIntoConstraints = false
        setContent(container)
    }

    private func setContent(_ view: NSView) {
        clearContent()
        contentView = view
        view.translatesAutoresizingMaskIntoConstraints = false
        terminalContainerBox.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: terminalContainerBox.topAnchor),
            view.bottomAnchor.constraint(equalTo: terminalContainerBox.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: terminalContainerBox.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: terminalContainerBox.trailingAnchor),
        ])
    }

    private func clearContent() {
        contentView?.removeFromSuperview()
        contentView = nil
    }

    // MARK: - Shell panel

    @objc private func toggleShell() {
        shellPanelVisible.toggle()
        if shellPanelVisible {
            let workDir = currentConsole.flatMap { sessionManager.workingDirectories[$0.id] }
                ?? currentTrack?.repoPath
                ?? FileManager.default.homeDirectoryForCurrentUser.path

            let panel = ShellTerminalPanelView(workingDirectory: workDir)
            panel.onLastTabClosed = { [weak self] in
                self?.shellPanelVisible = false
                panel.removeFromSuperview()
                self?.shellPanel = nil
            }
            panel.translatesAutoresizingMaskIntoConstraints = false
            splitView.addArrangedSubview(panel)
            splitView.setPosition(splitView.frame.height * 0.65, ofDividerAt: 0)
            shellPanel = panel
        } else {
            shellPanel?.removeFromSuperview()
            shellPanel = nil
        }
    }

    // MARK: - Activity panel

    func toggleActivity() {
        if let split = parent as? MainSplitViewController {
            split.toggleActivityPanel()
        }
    }

    // MARK: - Toolbar setup (placeholder — Xcode project adds real toolbar)

    private func setupToolbar() { }
}
