# Implementation Plan: mymux — Multi-Session Claude Code Orchestrator

**Branch**: `001-mymux-core-app` | **Date**: 2026-03-27 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `/specs/001-mymux-core-app/spec.md`

## Summary

Build mymux: a native macOS desktop application that orchestrates multiple
concurrent Claude Code terminal sessions. The app embeds full terminal
emulation via SwiftTerm, organizes sessions into named work tracks, monitors
session state via PTY output analysis, persists all organizational metadata
to SQLite, exposes MCP tools for Claude self-reporting, and fires OS
notifications when sessions need attention. A bundled Node.js MCP server
bridges Claude Code to the app via a Unix domain socket using NDJSON.

## Technical Context

**Language/Version**: Swift 5.9+ (Xcode 15+)
**Primary Dependencies**:
- SwiftTerm ~>1.11 — terminal emulation (PTY lifecycle, VT100/xterm, CoreText)
- GRDB.swift ~>7.0 — SQLite ORM with ValueObservation for reactive UI updates
- Node.js 20+ (runtime dep, not SPM) — runs the bundled MCP server subprocess
- esbuild (build-time dep) — bundles MCP server JS into single ESM file

**Storage**: SQLite at `~/.mymux/mymux.db` via GRDB DatabasePool

**Testing**: XCTest (unit + integration); UI acceptance via manual validation
per quickstart.md checkpoints

**Target Platform**: macOS 14.0 (Sonoma)+, Apple Silicon and Intel universal
binary; no App Sandbox (PTY access requires entitlement removal)

**Project Type**: Native macOS desktop application (.app bundle), Swift Package
Manager for dependencies

**Performance Goals**:
- 10+ simultaneous sessions without UI lag (60fps maintained)
- Terminal input latency <16ms (one frame at 60fps)
- Status detection within 500ms of state change (timer interval)
- Git status refresh within 10 seconds of file change

**Constraints**:
- No App Sandbox — PTY creation requires direct POSIX forkpty() access
- macOS 14+ only — uses NSOutlineView, UNUserNotificationCenter, Combine
- No third-party UI frameworks — AppKit only
- MCP server must be bundled in app Resources (no separate install step)

**Scale/Scope**: Single-developer personal tool; 3–10 concurrent sessions;
one machine, one user

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Criterion | Status | Notes |
|------|-----------|--------|-------|
| Q1 — Testability | Each user story has an acceptance scenario executable without manual UI observation | ✅ PASS | All 5 user stories in spec.md define an Independent Test; PTYOutputMonitor, persistence, and IPC layer are unit-testable in isolation |
| Q2 — Observability | Every state-changing operation lists log events it emits | ✅ PASS | Session state transitions log timestamp + session ID + track ID; all IPC errors log at ERROR level; notifications fire only after durable log write (see research.md §Observability) |
| Q3 — Persistence | Every new entity accounted for in persistence strategy; in-memory justified | ✅ PASS | WorkTrack, Console, ActivityLogEntry → SQLite; Session display status (active/thinking/waiting) and working directory → in-memory only, justified below |
| Q4 — Simplicity | No new third-party dep without Complexity Tracking entry | ✅ PASS | SwiftTerm, GRDB, and Node.js MCP server all entered in Complexity Tracking |

**In-memory justification (Gate Q3)**: Session display status is derived in
real time from PTY output analysis and cannot be durably persisted without
introducing a polling/recovery problem. Working directory is reported by Claude
at session start and re-established on restart via the SessionStart hook —
persisting it would create stale-path bugs after directory renames. Both
in-memory choices are documented in data-model.md.

**Post-Phase 1 re-check**: All gates still pass. No new deps introduced during
design. IPC protocol and MCP tool contracts formalize the observability
signals required by Gate Q2.

## Project Structure

### Documentation (this feature)

```text
specs/001-mymux-core-app/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   ├── mcp-tools.md     # MCP tool schemas (5 tools)
│   ├── ipc-protocol.md  # NDJSON Unix socket protocol
│   └── session-state-machine.md  # State transition contract
└── tasks.md             # Phase 2 output (/speckit.tasks — NOT created here)
```

### Source Code (repository root)

```text
mymux.xcodeproj          # Xcode project (or Package.swift if SPM-only)

Sources/mymux/
├── App/
│   ├── main.swift                  # NSApp entry point
│   ├── AppDelegate.swift           # Lifecycle, wires all services
│   └── WindowManager.swift         # NSWindow creation, MainSplitViewController
│
├── Models/
│   ├── WorkTrack.swift             # GRDB record + Identifiable
│   ├── Console.swift               # GRDB record; runtimeStatus enum
│   └── ActivityLogEntry.swift      # GRDB record
│
├── Services/
│   ├── SQLiteStore.swift           # DatabasePool, migrations, CRUD, ValueObservation
│   ├── SessionManager.swift        # Spawn/restart/remove sessions; workingDirectories dict
│   ├── IPCListener.swift           # POSIX Unix domain socket server
│   ├── IPCMessageHandler.swift     # Routes NDJSON messages to services
│   ├── ClaudeCommandBuilder.swift  # Builds claude CLI invocation
│   ├── MCPConfigGenerator.swift    # Writes per-terminal MCP JSON configs to /tmp
│   ├── GitStatusChecker.swift      # Background git polling, 10s interval
│   └── NotificationManager.swift  # UNUserNotificationCenter + dock badge
│
├── Terminal/
│   ├── WorkshopTerminalView.swift  # LocalProcessTerminalView subclass
│   ├── TerminalContainerView.swift # NSView wrapping terminal + monitor
│   ├── PTYOutputMonitor.swift      # Ring buffer, 500ms timer, state machine
│   ├── RingBuffer.swift            # Fixed-capacity circular byte buffer (4096B)
│   └── ANSIStripper.swift          # Regex ANSI escape removal
│
├── UI/
│   ├── MainSplitViewController.swift
│   ├── SidebarViewController.swift          # NSOutlineView, tracks + consoles
│   ├── TerminalAreaViewController.swift     # Center column: toolbar + terminal
│   ├── ActivityPanelView.swift              # Right panel: timestamped log
│   ├── ShellTerminalPanelView.swift         # Bottom shell tab bar
│   ├── StatusDotView.swift                  # Colored status circle NSView
│   ├── NewTrackSheet.swift                  # Modal form for track creation
│   └── SuspendedSessionView.swift           # Placeholder + Restart button
│
└── MCP/                            # (compiled into app, not separate target)
    └── (handled by mymux-mcp-server/)

mymux-mcp-server/
├── src/
│   └── index.mjs                   # MCP server source (ESM, top-level await)
├── dist/
│   └── mymux-mcp-server.mjs        # esbuild output — copied to app Resources
└── package.json

Tests/mymuxTests/
├── Models/
│   ├── WorkTrackTests.swift
│   └── ConsoleTests.swift
├── Services/
│   ├── SQLiteStoreTests.swift      # In-memory GRDB database
│   ├── PTYOutputMonitorTests.swift # Ring buffer + state machine
│   └── ANSIStripperTests.swift
└── Integration/
    ├── IPCRoundTripTests.swift     # Real Unix socket, loopback
    └── PersistenceRestoreTests.swift
```

**Structure Decision**: Single macOS app target. MCP server lives in a
sibling `mymux-mcp-server/` directory, built separately with esbuild and
copied to the app's `Resources/` during the Xcode build phase. No separate
framework targets — all Swift code is in one target to avoid SPM complexity.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|--------------------------------------|
| SwiftTerm dependency | Full VT100/xterm terminal emulation with PTY management; 24-bit color, scrollback, CoreText rendering | Implementing PTY + terminal emulation from scratch would be 10k+ lines and maintenance-prohibitive; no simpler alternative provides equivalent fidelity |
| GRDB.swift dependency | Type-safe SQLite with ValueObservation for reactive UI updates on activity log | Raw SQLite C API requires manual type bridging and polling; Foundation's CoreData is heavier and requires managed object contexts; GRDB is the minimal ORM for this use case |
| Node.js MCP server subprocess | MCP protocol SDK only exists for Node.js and Python; Claude Code communicates with MCP servers via stdio subprocess | Reimplementing the MCP protocol in Swift would require maintaining parity with the MCP spec; the bundled JS approach (single esbuild output file) is the simplest compliant path |
| esbuild (build-time) | Bundles Node.js MCP server + dependencies into a single portable ESM file for app Resources | npm install at runtime on user's machine is fragile; shipping node_modules/ in the app bundle is impractical in size |
