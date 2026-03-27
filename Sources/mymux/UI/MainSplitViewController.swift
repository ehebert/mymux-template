import AppKit

final class MainSplitViewController: NSSplitViewController {
    let sidebarVC: SidebarViewController
    let terminalAreaVC: TerminalAreaViewController
    let activityPanelVC: ActivityPanelViewController

    init(store: SQLiteStore, sessionManager: SessionManager) {
        sidebarVC = SidebarViewController(store: store, sessionManager: sessionManager)
        terminalAreaVC = TerminalAreaViewController(sessionManager: sessionManager)
        activityPanelVC = ActivityPanelViewController(store: store)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    override func viewDidLoad() {
        super.viewDidLoad()

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarVC)
        sidebarItem.minimumThickness = 200
        sidebarItem.maximumThickness = 350
        addSplitViewItem(sidebarItem)

        let centerItem = NSSplitViewItem(viewController: terminalAreaVC)
        centerItem.minimumThickness = 400
        addSplitViewItem(centerItem)

        let activityItem = NSSplitViewItem(viewController: activityPanelVC)
        activityItem.minimumThickness = 200
        activityItem.maximumThickness = 300
        activityItem.isCollapsed = false
        addSplitViewItem(activityItem)

        splitView.isVertical = true
        splitView.dividerStyle = .thin

        sidebarVC.onConsoleSelected = { [weak self] console in
            self?.terminalAreaVC.showConsole(console)
            self?.activityPanelVC.setFocusedTerminal(console?.id)
        }
    }

    func toggleActivityPanel() {
        guard let item = splitViewItems.last else { return }
        item.animator().isCollapsed.toggle()
    }
}
