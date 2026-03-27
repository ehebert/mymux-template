import AppKit
import SwiftTerm

/// Subclass of LocalProcessTerminalView that intercepts PTY output for monitoring.
/// CRITICAL: Do NOT also conform this to TerminalViewDelegate — LocalProcessTerminalView
/// already conforms internally, causing duplicate conformance and undefined behavior.
final class WorkshopTerminalView: LocalProcessTerminalView {
    var outputMonitor: PTYOutputMonitor?

    /// Called by SwiftTerm internally when new data arrives from the PTY.
    override func send(data: ArraySlice<UInt8>) {
        outputMonitor?.receivedBytes(Array(data))
        super.send(data: data)
    }
}
