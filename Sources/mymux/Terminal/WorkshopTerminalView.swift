import AppKit
import SwiftTerm

/// Subclass of LocalProcessTerminalView that intercepts PTY output for monitoring.
/// CRITICAL: Do NOT also conform this to TerminalViewDelegate — LocalProcessTerminalView
/// already conforms internally, causing duplicate conformance and undefined behavior.
final class WorkshopTerminalView: LocalProcessTerminalView {
    var outputMonitor: PTYOutputMonitor?

    /// Called by SwiftTerm when new data arrives from the PTY process.
    /// `dataReceived` is `open` in LocalProcessTerminalView, so this override is valid.
    override func dataReceived(slice: ArraySlice<UInt8>) {
        outputMonitor?.receivedBytes(Array(slice))
        super.dataReceived(slice: slice)
    }
}
