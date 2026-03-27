import AppKit

final class StatusDotView: NSView {
    var status: DisplayStatus = .suspended {
        didSet {
            needsDisplay = true
            updateAnimation()
        }
    }

    private var pulseLayer: CALayer?

    override var intrinsicContentSize: NSSize { NSSize(width: 10, height: 10) }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let inset: CGFloat = 1
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let path = NSBezierPath(ovalIn: rect)
        color(for: status).setFill()
        path.fill()

        if case .waiting = status {
            NSColor.orange.setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }

    // MARK: - Private

    private func color(for status: DisplayStatus) -> NSColor {
        switch status {
        case .active:    return .systemGreen
        case .thinking:  return .systemBlue
        case .waiting:   return .systemOrange
        case .suspended: return .systemGray
        case .completed: return NSColor.systemGray.withAlphaComponent(0.5)
        }
    }

    private func updateAnimation() {
        pulseLayer?.removeFromSuperlayer()
        pulseLayer = nil

        guard case .thinking = status else { return }

        wantsLayer = true
        let pulse = CALayer()
        pulse.frame = layer?.bounds ?? .zero
        pulse.cornerRadius = pulse.frame.width / 2
        pulse.backgroundColor = NSColor.systemBlue.cgColor
        layer?.addSublayer(pulse)
        pulseLayer = pulse

        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1.0
        anim.toValue = 0.2
        anim.duration = 0.8
        anim.autoreverses = true
        anim.repeatCount = .infinity
        pulse.add(anim, forKey: "pulse")
    }
}
