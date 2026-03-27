import AppKit
import SwiftTerm

final class ShellTerminalPanelView: NSView {
    var onLastTabClosed: (() -> Void)?

    private var shellViews: [LocalProcessTerminalView] = []
    private var tabButtons: [NSButton] = []
    private var activeIndex: Int = 0
    private var workingDirectory: String
    private let tabBar: NSView = NSView()
    private let terminalArea: NSView = NSView()

    init(workingDirectory: String) {
        self.workingDirectory = workingDirectory
        super.init(frame: .zero)
        setupLayout()
        addNewTab()
    }

    required init?(coder: NSCoder) { fatalError() }

    func setWorkingDirectory(_ path: String) {
        workingDirectory = path
    }

    // MARK: - Layout

    private func setupLayout() {
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        terminalArea.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabBar)
        addSubview(terminalArea)

        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: 28),
            terminalArea.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            terminalArea.bottomAnchor.constraint(equalTo: bottomAnchor),
            terminalArea.leadingAnchor.constraint(equalTo: leadingAnchor),
            terminalArea.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    private func rebuildTabBar() {
        tabBar.subviews.forEach { $0.removeFromSuperview() }
        tabButtons.removeAll()

        let stack = NSStackView()
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        tabBar.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: tabBar.leadingAnchor, constant: 4),
            stack.centerYAnchor.constraint(equalTo: tabBar.centerYAnchor),
        ])

        for (i, _) in shellViews.enumerated() {
            let label = tabName(for: i)
            let tab = NSButton(title: label, target: self, action: #selector(tabClicked(_:)))
            tab.tag = i
            tab.bezelStyle = .inline

            let close = NSButton(title: "×", target: self, action: #selector(closeTab(_:)))
            close.tag = i
            close.bezelStyle = .inline
            close.isBordered = false

            let row = NSStackView(views: [tab, close])
            row.spacing = 2
            stack.addArrangedSubview(row)
            tabButtons.append(tab)
        }

        let addBtn = NSButton(title: "+", target: self, action: #selector(addTab))
        addBtn.bezelStyle = .inline
        stack.addArrangedSubview(addBtn)
    }

    private func tabName(for index: Int) -> String {
        let shell = ProcessInfo.processInfo.environment["SHELL"]?.components(separatedBy: "/").last ?? "zsh"
        return index == 0 ? shell : "\(shell) (\(index + 1))"
    }

    private func showTab(at index: Int) {
        activeIndex = index
        terminalArea.subviews.forEach { $0.removeFromSuperview() }
        guard index < shellViews.count else { return }
        let tv = shellViews[index]
        tv.translatesAutoresizingMaskIntoConstraints = false
        terminalArea.addSubview(tv)
        NSLayoutConstraint.activate([
            tv.topAnchor.constraint(equalTo: terminalArea.topAnchor),
            tv.bottomAnchor.constraint(equalTo: terminalArea.bottomAnchor),
            tv.leadingAnchor.constraint(equalTo: terminalArea.leadingAnchor),
            tv.trailingAnchor.constraint(equalTo: terminalArea.trailingAnchor),
        ])
    }

    // MARK: - Tab management

    private func addNewTab() {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let tv = LocalProcessTerminalView(frame: .zero)
        tv.startProcess(
            executable: shell,
            args: [],
            environment: ProcessInfo.processInfo.environment,
            execName: nil
        )
        shellViews.append(tv)
        rebuildTabBar()
        showTab(at: shellViews.count - 1)
    }

    @objc private func addTab() { addNewTab() }

    @objc private func tabClicked(_ sender: NSButton) {
        showTab(at: sender.tag)
    }

    @objc private func closeTab(_ sender: NSButton) {
        let idx = sender.tag
        guard idx < shellViews.count else { return }
        shellViews[idx].process?.terminate()
        shellViews.remove(at: idx)

        if shellViews.isEmpty {
            onLastTabClosed?()
            return
        }

        rebuildTabBar()
        showTab(at: min(activeIndex, shellViews.count - 1))
    }
}
