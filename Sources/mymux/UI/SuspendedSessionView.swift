import AppKit

final class SuspendedSessionView: NSView {
    var onRestart: (() -> Void)?

    init(consoleName: String) {
        super.init(frame: .zero)

        let title = NSTextField(labelWithString: "Session Suspended")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.alignment = .center

        let subtitle = NSTextField(labelWithString: consoleName)
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        let restartBtn = NSButton(title: "Restart Session", target: self, action: #selector(restart))
        restartBtn.bezelStyle = .rounded
        (restartBtn.cell as? NSButtonCell)?.setButtonType(.momentaryPushIn)
        restartBtn.keyEquivalent = "\r"

        let stack = NSStackView(views: [title, subtitle, restartBtn])
        stack.orientation = .vertical
        stack.spacing = 16
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func restart() {
        onRestart?()
    }
}
