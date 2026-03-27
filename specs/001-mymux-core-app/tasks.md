---

description: "Task list for mymux — Multi-Session Claude Code Orchestrator"
---

# Tasks: mymux — Multi-Session Claude Code Orchestrator

**Input**: Design documents from `/specs/001-mymux-core-app/`
**Prerequisites**: plan.md ✅ spec.md ✅ research.md ✅ data-model.md ✅ contracts/ ✅ quickstart.md ✅

**Tests**: Included per Constitution Principle I (Testability-First, NON-NEGOTIABLE). Tests are
written FIRST and MUST fail before implementation begins.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing.

## Format: `[ID] [P?] [Story?] Description`

- **[P]**: Can run in parallel (different files, no incomplete dependencies)
- **[Story]**: User story this task belongs to (US1–US5)
- Include exact file paths in every description

## Path Conventions

Single macOS app target:
- `Sources/mymux/App/` — AppDelegate, WindowManager, main.swift
- `Sources/mymux/Models/` — GRDB record types
- `Sources/mymux/Services/` — business logic, data access, IPC
- `Sources/mymux/Terminal/` — terminal view, PTY monitoring, ring buffer
- `Sources/mymux/UI/` — view controllers, custom NSViews
- `Tests/mymuxTests/` — XCTest suites (Models/, Services/, Integration/)
- `mymux-mcp-server/` — Node.js MCP server source + bundle

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project scaffolding, dependency configuration, build pipeline.

- [X] T001 Create Xcode project `mymux` with macOS App target; set deployment target to macOS 14.0; disable App Sandbox entitlement; set bundle ID to `com.mymux.app` in `mymux.xcodeproj`
- [X] T002 [P] Add SwiftTerm SPM package dependency (`https://github.com/migueldeicaza/SwiftTerm`, from: `"1.11.0"`) to the Xcode project; link `SwiftTerm` to the mymux target
- [X] T003 [P] Add GRDB.swift SPM package dependency (from: `"7.0.0"`) to the Xcode project; link `GRDB` to the mymux target
- [X] T004 [P] Create `mymux-mcp-server/package.json` with `@modelcontextprotocol/sdk` dependency; add `"build": "esbuild src/index.mjs --bundle --platform=node --format=esm --outfile=dist/mymux-mcp-server.mjs"` script
- [X] T005 Create all source folder stubs: `Sources/mymux/App/`, `Sources/mymux/Models/`, `Sources/mymux/Services/`, `Sources/mymux/Terminal/`, `Sources/mymux/UI/`, `Tests/mymuxTests/Models/`, `Tests/mymuxTests/Services/`, `Tests/mymuxTests/Integration/` (add a `.gitkeep` to each)
- [X] T006 [P] Add XCTest target `mymuxTests` to the Xcode project; configure test target to link `GRDB` and `mymux` modules
- [X] T007 Add Xcode "Run Script" build phase (runs before Compile Sources) that executes `cd "${SRCROOT}/mymux-mcp-server" && npm run build && cp dist/mymux-mcp-server.mjs "${TARGET_BUILD_DIR}/${PRODUCT_NAME}.app/Contents/Resources/mymux-mcp-server.mjs"`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core models, database layer, utility types, and app skeleton that ALL user stories require.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T008 [P] Implement `WorkTrack` GRDB record in `Sources/mymux/Models/WorkTrack.swift` — struct with all fields from data-model.md (`id: UUID`, `name: String`, `repoPath: String?`, `branch: String?`, `contextNotes: String`, `status: String`, `createdAt: Date`, `updatedAt: Date`); conform to `FetchableRecord`, `PersistableRecord`, `Identifiable`
- [X] T009 [P] Implement `Console` GRDB record in `Sources/mymux/Models/Console.swift` — struct with fields from data-model.md (`id: UUID`, `trackId: UUID`, `name: String`, `worktreeName: String`, `runtimeStatus: RuntimeStatus`, `createdAt: Date`, `lastAccessedAt: Date?`); add `RuntimeStatus` enum (`live`, `suspended`, `completed`) and `DisplayStatus` enum (`active`, `thinking`, `waiting`, `suspended`, `completed`) as non-persisted Swift types in the same file
- [X] T010 [P] Implement `ActivityLogEntry` GRDB record in `Sources/mymux/Models/ActivityLogEntry.swift` — struct with fields (`id: UUID`, `terminalId: UUID`, `message: String`, `createdAt: Date`); conform to `FetchableRecord`, `PersistableRecord`, `Identifiable`
- [X] T011 [P] Implement `RingBuffer` in `Sources/mymux/Terminal/RingBuffer.swift` — fixed-capacity 4096-byte circular buffer; `mutating func write(_ bytes: [UInt8])`; `func trailing(_ count: Int) -> [UInt8]`; overwrites oldest bytes when full
- [X] T012 [P] Implement `ANSIStripper` in `Sources/mymux/Terminal/ANSIStripper.swift` — `NSRegularExpression` compiled once at init with pattern `\x1B(\[[0-9;]*[mGKHJA-Z]|\(B)`; `static func strip(_ input: String) -> String`
- [X] T013 Implement `SQLiteStore` in `Sources/mymux/Services/SQLiteStore.swift` — `DatabasePool` at `~/.mymux/mymux.db` (create directory if absent); `DatabaseMigrator` with migration 1 (create `work_tracks`, `terminals`, `activity_log` tables + indexes per data-model.md schema); CRUD methods for all three models; error handling logs `[DB_WRITE]` on success and `[DB_ERROR]` on failure (depends on T008, T009, T010)
- [X] T014 Implement `AppDelegate` in `Sources/mymux/App/AppDelegate.swift` — `applicationDidFinishLaunching`: initialize `SQLiteStore`, `SessionManager`, `IPCListener`, `NotificationManager`, `GitStatusChecker`, `WindowManager`; `applicationWillTerminate`: stub comment `// US3: mark sessions suspended`; request `UNUserNotificationCenter` authorization on launch
- [X] T015 Implement `WindowManager` in `Sources/mymux/App/WindowManager.swift` — create `NSWindow` (1200×800, resizable, titled); instantiate `MainSplitViewController`; set as window's content view controller; show window
- [X] T016 Create `MainSplitViewController` skeleton in `Sources/mymux/UI/MainSplitViewController.swift` — `NSSplitViewController` with three `NSSplitViewItem`s: sidebar (min/max 200–350px, holds `SidebarViewController`), center (flexible, holds `TerminalAreaViewController`), activity panel (min/max 200–300px, holds `ActivityPanelViewController`); wire selection change from sidebar to terminal area
- [X] T017 [P] Write `WorkTrackTests` in `Tests/mymuxTests/Models/WorkTrackTests.swift` — test GRDB round-trip (insert → fetch), field mapping, cascade delete constraint
- [X] T018 [P] Write `ConsoleTests` in `Tests/mymuxTests/Models/ConsoleTests.swift` — test GRDB round-trip, `runtimeStatus` enum encoding, `worktreeName` immutability assertion
- [X] T019 [P] Write `RingBufferTests` in `Tests/mymuxTests/Services/RingBufferTests.swift` — test write, wrap-around (capacity exceeded), `trailing(_:)` correctness on partial and full buffer
- [X] T020 [P] Write `ANSIStripperTests` in `Tests/mymuxTests/Services/ANSIStripperTests.swift` — test color codes (`\x1B[31m`), cursor sequences (`\x1B[2J`), chained sequences, and plain text passthrough
- [X] T021 Write `SQLiteStoreTests` in `Tests/mymuxTests/Services/SQLiteStoreTests.swift` — use in-memory `DatabaseQueue` (`:memory:`); test WorkTrack CRUD, Console CRUD, ActivityLogEntry insert/fetch, cascade delete (delete track → consoles → activity_log), GRDB `ValueObservation` fires on insert (depends on T013)

**Checkpoint**: Foundation ready — all tests pass, app builds and launches to empty window.

---

## Phase 3: User Story 1 — Real-Time Session Status (Priority: P1) 🎯 MVP

**Goal**: A developer can see the status of running Claude Code sessions at a glance in the
sidebar (active/thinking/waiting/suspended) and receive a macOS notification when any session
enters the waiting state.

**Independent Test**: Launch app → create one track → add one console → observe sidebar status
indicators cycle through active → thinking → waiting as Claude starts and reaches its prompt →
confirm macOS notification fires. See `quickstart.md` §US1 for full validation steps.

### Tests for US1 (write FIRST — must fail before implementation)

- [X] T022 [P] Write `PTYOutputMonitorTests` in `Tests/mymuxTests/Services/PTYOutputMonitorTests.swift` — test state machine: feed synthetic byte stream → assert transitions active→thinking→waiting; test prompt detection for all 8 patterns; test ANSI stripping is applied before pattern match; test silence threshold (~1 second)
- [X] T023 [P] Write `NotificationManagerTests` in `Tests/mymuxTests/Services/NotificationManagerTests.swift` — test dock badge increment/decrement on waiting-state changes; test notification content fields

### Implementation for US1

- [X] T024 [P] [US1] Create `WorkshopTerminalView` in `Sources/mymux/Terminal/WorkshopTerminalView.swift` — subclass of `LocalProcessTerminalView`; override `send(data:)` to intercept all bytes and forward to an injected `PTYOutputMonitor` before passing to super; implement `LocalProcessTerminalViewDelegate` for `processTerminated()` callback; do NOT also conform to `TerminalViewDelegate` (causes duplicate conformance — see research.md)
- [X] T025 [P] [US1] Create `TerminalContainerView` in `Sources/mymux/Terminal/TerminalContainerView.swift` — `NSView` subclass that owns one `WorkshopTerminalView` and one `PTYOutputMonitor`; exposes `displayStatus: DisplayStatus` (published via `NotificationCenter`); manages view layout (terminal fills container)
- [X] T026 [US1] Implement `PTYOutputMonitor` in `Sources/mymux/Terminal/PTYOutputMonitor.swift` — owns `RingBuffer` (4096 bytes); tracks `lastOutputTimestamp: Date`; `DispatchSourceTimer` firing every 500ms on a background queue; `func receivedBytes(_ bytes: [UInt8])` updates ring buffer and timestamp; timer handler: if silence >~1s AND trailing bytes (ANSI-stripped) match any prompt pattern → emit `waiting`; if silence >~1s AND no match → emit `thinking`; if output recent → emit `active`; compile 8 prompt patterns (see contracts/session-state-machine.md) as `NSRegularExpression` once at init; emit state change by calling injected closure `onStateChange: (DisplayStatus) -> Void`; log `[STATE_CHANGE]`, `[PROMPT_DETECTED]` structured tags (depends on T011, T012, T022)
- [X] T027 [US1] Implement `StatusDotView` in `Sources/mymux/UI/StatusDotView.swift` — `NSView` subclass that draws a colored circle via `draw(_:)` using `NSBezierPath`; `var status: DisplayStatus { didSet { needsDisplay = true } }`; colors: green (active), pulsing blue (thinking — Core Animation opacity animation), amber (waiting), gray (suspended), dim checkmark (completed); `[!]` badge for waiting state rendered as overlapping `NSTextField`
- [X] T028 [US1] Implement `ClaudeCommandBuilder` in `Sources/mymux/Services/ClaudeCommandBuilder.swift` — `func buildNewSession(console: Console, track: WorkTrack, mcpConfigPath: String, systemPrompt: String) -> (command: String, args: [String])`; produces `claude --worktree <worktreeName> --mcp-config <path> --allowedTools "mcp__mymux__*" --system-prompt <prompt>` from data in plan.md; separate `func buildRestartSession(...)` with `--continue` flag (used in US3)
- [X] T029 [US1] Implement `MCPConfigGenerator` in `Sources/mymux/Services/MCPConfigGenerator.swift` — `func generateConfig(for console: Console) throws -> String` writes JSON to `/tmp/mymux-mcp/mcp-<uuid>.json`; creates directory if absent; JSON structure: `{mcpServers: {mymux: {command: "node", args: ["<Resources path>/mymux-mcp-server.mjs"], env: {MYMUX_TERMINAL_ID: "<uuid>", MYMUX_SOCKET_PATH: "/tmp/mymux-ipc.sock"}}}}`; `func clearTempConfigs()` for app launch cleanup
- [X] T030 [US1] Implement `SessionManager` (partial — spawn only) in `Sources/mymux/Services/SessionManager.swift` — `var terminalViews: [UUID: TerminalContainerView]`; `var workingDirectories: [UUID: String]`; `func spawnSession(for console: Console, track: WorkTrack) throws` — generates MCP config, builds command, starts `WorkshopTerminalView` in `TerminalContainerView`, registers in `terminalViews`; wires `PTYOutputMonitor.onStateChange` to update `console.displayStatus` and post `NSNotification`; logs `[PROCESS_EXIT]` on process termination (depends on T028, T029, T026)
- [X] T031 [US1] Implement `NotificationManager` in `Sources/mymux/Services/NotificationManager.swift` — `func notifyWaiting(console: Console, track: WorkTrack)`: log `[NOTIFY]` FIRST, then fire `UNUserNotificationCenter` notification with title = track.name, body = "\(console.name) is waiting for input"; `func updateDockBadge(waitingCount: Int)`: set `NSApp.dockTile.badgeLabel`; `func notifyCustom(message: String, urgency: String, sessionId: UUID)` for MCP `notify_user` tool (used in US4) (depends on T023)
- [X] T032 [US1] Implement `NewTrackSheet` (minimal, US1 scope) in `Sources/mymux/UI/NewTrackSheet.swift` — `NSViewController` presented as sheet; form with: `NSTextField` for Name (required); `NSButton` "Choose…" for Repository Path (optional, opens `NSOpenPanel` for directory); "Create" and "Cancel" buttons; on Create: validate name non-empty, call `SQLiteStore.insertTrack(_:)` then `SQLiteStore.insertConsole(_:)`, dismiss sheet
- [X] T033 [US1] Implement `SidebarViewController` (US1 scope) in `Sources/mymux/UI/SidebarViewController.swift` — `NSOutlineView` with two levels (tracks as parents, consoles as children); data source loads from `SQLiteStore`; each console row shows: `StatusDotView` + name label; each track header shows: name + "+" button (calls `SessionManager.spawnSession`) + waiting-count badge (amber `NSTextField`, hidden when count = 0); "+" button at top of sidebar triggers `NewTrackSheet`; subscribe to `DisplayStatus` notifications to refresh status dots and track badges; subscribe to GRDB `ValueObservation` on tracks+consoles to reload outline (depends on T027, T032, T030, T013)
- [X] T034 [US1] Implement `TerminalAreaViewController` (US1 scope) in `Sources/mymux/UI/TerminalAreaViewController.swift` — owns a `TerminalContainerView` for the currently focused console; shows empty state message when no console selected; shows `SuspendedSessionView` stub (just "Suspended" label for now) when selected console is suspended; toolbar with two `NSButton`s: "Shell" toggle (stub) and "Activity" toggle (stub); wired from `SidebarViewController` selection changes via `MainSplitViewController` (depends on T025)
- [X] T035 [US1] Wire US1 end-to-end: update `AppDelegate` to instantiate `SessionManager`, `NotificationManager`, `MCPConfigGenerator`; pass `SQLiteStore` to `SidebarViewController`; connect sidebar selection → `TerminalAreaViewController`; connect `PTYOutputMonitor` state changes → `NotificationManager.notifyWaiting` on transition to `.waiting`; ensure notification fires AFTER state is logged (Constitution Principle II) (depends on T030, T031, T033, T034)

**Checkpoint**: US1 fully functional — app launches, track created, console started, status dots change, notification fires on waiting state. Run `quickstart.md` §US1 validation.

---

## Phase 4: User Story 2 — Work Track & Console Management (Priority: P2)

**Goal**: Developers can create, rename, delete, and reorganize tracks and consoles. Full CRUD with
context menus and drag-and-drop.

**Independent Test**: Create two tracks → add consoles → drag console between tracks → delete a
track → verify all removed. See `quickstart.md` §US2.

### Tests for US2

- [X] T036 [P] Write `SidebarDragTests` in `Tests/mymuxTests/Services/SidebarDragTests.swift` — test that dragging a console row from one track to another updates `console.trackId` in the database and the outline view reloads

### Implementation for US2

- [X] T037 [P] [US2] Expand `NewTrackSheet` in `Sources/mymux/UI/NewTrackSheet.swift` — add optional fields: Branch (`NSTextField`), Context Notes (`NSTextView`, scrollable); layout with `NSGridView`; pass all fields to `SQLiteStore.insertTrack(_:)` on Create
- [X] T038 [P] [US2] Add `SQLiteStore` CRUD for delete operations in `Sources/mymux/Services/SQLiteStore.swift` — `func deleteTrack(id: UUID)` (cascade deletes consoles + activity_log); `func deleteConsole(id: UUID)` (cascade deletes activity_log); `func updateConsoleName(_ name: String, for id: UUID)`; `func updateConsoleTrack(_ trackId: UUID, for id: UUID)`; log all operations with `[DB_WRITE]`
- [X] T039 [US2] Add context menus to `SidebarViewController` in `Sources/mymux/UI/SidebarViewController.swift` — override `menu(for:)` on `NSOutlineView`; console row menu: "New Console", "Delete Console" (with confirmation `NSAlert`), "Restart" (visible only when suspended); track header menu: "New Console", "Delete Track" (confirmation alert listing count of consoles to be deleted); on delete: call `SessionManager.removeSession(id:)` or `SQLiteStore.deleteTrack(id:)`, then reload outline (depends on T038)
- [X] T040 [US2] Implement drag-and-drop in `SidebarViewController` — implement `NSOutlineViewDataSource` drag methods: `outlineView(_:pasteboardWriterForItem:)` writes console UUID; `outlineView(_:validateDrop:proposedItem:proposedChildIndex:)` accepts drop only onto track rows; `outlineView(_:acceptDrop:item:childIndex:)` calls `SQLiteStore.updateConsoleTrack(_:for:)` and reloads; show visual insertion indicator (depends on T038)
- [X] T041 [US2] Implement `SessionManager.removeSession(id:)` in `Sources/mymux/Services/SessionManager.swift` — send SIGHUP to child process (via PTY teardown: close the `LocalProcessTerminalView`), remove from `terminalViews` dict, update `runtimeStatus = .suspended` in SQLite; log `[PROCESS_EXIT]` (depends on T038)
- [X] T042 [US2] Add "New Console" action to track "+" button in `SidebarViewController` — when clicked: call `SQLiteStore.insertConsole(_:)` with derived `worktreeName` from display name via `String.toKebabCase()`; call `SessionManager.spawnSession(for:track:)`; reload outline row (depends on T038)
- [X] T043 [US2] Implement `String.toKebabCase()` extension in `Sources/mymux/Extensions/StringExtensions.swift` — lowercase, replace spaces with hyphens, strip non-alphanumeric except hyphens; "Auth Refactor" → "auth-refactor"

**Checkpoint**: US2 fully functional — all CRUD operations work, drag-drop moves consoles between tracks, delete removes processes and DB records. Run `quickstart.md` §US2 validation.

---

## Phase 5: User Story 3 — Session Persistence Across Restarts (Priority: P3)

**Goal**: All tracks and consoles survive app quit. Suspended sessions can be restarted and Claude
resumes prior conversation history.

**Independent Test**: Create tracks+consoles → quit app → relaunch → confirm all shown as suspended
→ click Restart → confirm Claude resumes. See `quickstart.md` §US3.

### Tests for US3

- [X] T044 [P] Write `PersistenceRestoreTests` in `Tests/mymuxTests/Integration/PersistenceRestoreTests.swift` — create tracks+consoles in in-memory DB, call app-quit handler, verify all `runtimeStatus = .suspended`; simulate relaunch, verify sidebar data loaded correctly
- [X] T045 [P] Write `ClaudeCommandBuilderTests` in `Tests/mymuxTests/Services/ClaudeCommandBuilderTests.swift` — test `buildRestartSession(...)` produces correct `--continue --worktree` flags; test `buildNewSession(...)` produces correct flags without `--continue`

### Implementation for US3

- [X] T046 [US3] Implement app-quit handler in `Sources/mymux/App/AppDelegate.swift` — fill in `applicationWillTerminate` stub: call `SessionManager.suspendAllLiveSessions()` which sets `runtimeStatus = .suspended` for all live consoles in SQLite; PTY teardown via `TerminalContainerView` destruction sends SIGHUP to child processes; log `[STATE_CHANGE] to=suspended` for each session (depends on T038)
- [X] T047 [US3] Implement app-launch restore in `AppDelegate.applicationDidFinishLaunching` in `Sources/mymux/App/AppDelegate.swift` — after DB init: call `SQLiteStore.fetchAllActiveTracks()` + `SQLiteStore.fetchAllConsoles()`; clear `/tmp/mymux-mcp/` via `MCPConfigGenerator.clearTempConfigs()`; pass loaded data to `SidebarViewController` for initial population; all restored consoles show `displayStatus = .suspended` (depends on T013, T046)
- [X] T048 [US3] Implement `SuspendedSessionView` in `Sources/mymux/UI/SuspendedSessionView.swift` — `NSView` subclass: "Session Suspended" label (centered), subtitle showing console name, prominent "Restart" `NSButton`; button action calls `SessionManager.restartSession(console:track:)` (depends on T049)
- [X] T049 [US3] Implement `SessionManager.restartSession(console:track:)` in `Sources/mymux/Services/SessionManager.swift` — generate new MCP config; call `ClaudeCommandBuilder.buildRestartSession(...)` with `--continue --worktree <worktreeName>` flags; spawn new `WorkshopTerminalView` in new `TerminalContainerView`; update `runtimeStatus = .live` in SQLite; add to `terminalViews`; post notification for `TerminalAreaViewController` to switch from `SuspendedSessionView` to live terminal (depends on T028, T044, T045)
- [X] T050 [US3] Update `TerminalAreaViewController` in `Sources/mymux/UI/TerminalAreaViewController.swift` — on console selection: if `runtimeStatus == .suspended`, show `SuspendedSessionView`; if live, show `TerminalContainerView`; on restart notification, swap view without reloading sidebar; on `runtimeStatus` transitions, update view (depends on T048, T049)
- [X] T051 [US3] Install SessionStart hook: in `AppDelegate.applicationDidFinishLaunching` in `Sources/mymux/App/AppDelegate.swift` — read `~/.claude/settings.json`; merge in hook config that causes Claude to call `set_working_directory` on every session start (both fresh and `--continue`); write back; handle missing file gracefully (create if absent)

**Checkpoint**: US3 fully functional — tracks+consoles survive quit/relaunch, suspended consoles show Restart button, clicking Restart resumes Claude conversation. Run `quickstart.md` §US3 validation.

---

## Phase 6: User Story 4 — Claude Reports Activity and Requests Input (Priority: P4)

**Goal**: Claude sessions can log activity to the app's panel, send notifications, update their
title, and block waiting for native dialog input — all via MCP tools over Unix socket IPC.

**Independent Test**: Run Claude session → call each MCP tool → verify activity panel shows entries,
notification fires, dialog appears and blocks, title updates. See `quickstart.md` §US4.

### Tests for US4

- [X] T052 [P] Write `IPCRoundTripTests` in `Tests/mymuxTests/Integration/IPCRoundTripTests.swift` — start real `IPCListener` in test; connect a test client socket; send hello handshake; send each message type; assert correct `ack` or `input_response` returned; test unknown type → error ack; test malformed JSON → no crash
- [X] T053 [P] Write `ActivityPanelTests` in `Tests/mymuxTests/Services/ActivityPanelTests.swift` — test GRDB `ValueObservation` fires when `ActivityLogEntry` is inserted; test entries filtered by `terminalId`; test ordering by `createdAt` ASC

### Implementation for US4

- [X] T054 [US4] Create `mymux-mcp-server/src/index.mjs` — Node.js ESM MCP server; connect to Unix socket at `process.env.MYMUX_SOCKET_PATH`; send `hello` with `terminal_id = process.env.MYMUX_TERMINAL_ID`; await `hello_ack`; register 5 MCP tools (`set_working_directory`, `log_activity`, `set_terminal_title`, `notify_user`, `request_user_input`) using `@modelcontextprotocol/sdk`; each tool handler sends NDJSON request to socket with unique `req_id`, awaits correlated response, returns result to Claude; implement 5-minute timeout for `request_user_input`; handle connection errors gracefully (log to stderr)
- [X] T055 [US4] Implement `IPCListener` in `Sources/mymux/Services/IPCListener.swift` — bind POSIX Unix domain socket to `/tmp/mymux-ipc.sock` (unlink first if exists); accept new connections via `DispatchSource.makeReadSource`; per-connection: read NDJSON lines, buffer incomplete lines; parse `hello` handshake (register `terminal_id → fd` mapping); route subsequent messages to `IPCMessageHandler`; log `[IPC_CONNECT]`, `[IPC_HELLO]`, `[IPC_MSG]`, `[IPC_DISCONNECT]`, `[IPC_ERROR]`; close connection if no `hello` within 5 seconds (depends on T052)
- [X] T056 [US4] Implement `IPCMessageHandler` in `Sources/mymux/Services/IPCMessageHandler.swift` — routes each NDJSON message by `type` field to the appropriate service call; dispatches all handler callbacks on `DispatchQueue.main`; sends `ack` or `input_response` back via `IPCListener`; handles unknown type with error ack; handles malformed JSON with log + no response (depends on T055)
- [X] T057 [US4] Implement `set_working_directory` handler in `IPCMessageHandler` — validate path is absolute; call `SessionManager.setWorkingDirectory(_:for:)`; start git polling for this terminal; send `ack ok`; log `[SET_WD]` (depends on T056)
- [X] T058 [US4] Implement `log_activity` handler in `IPCMessageHandler` — validate message non-empty; truncate to 1000 chars if needed; call `SQLiteStore.insertActivityLog(_:)` (write MUST complete before returning ack); send `ack ok`; log `[DB_WRITE]` (depends on T056)
- [X] T059 [US4] Implement `set_terminal_title` handler in `IPCMessageHandler` — validate title non-empty; call `SQLiteStore.updateConsoleName(_:for:)`; post `NSNotification` for sidebar reload; send `ack ok` (depends on T056, T038)
- [X] T060 [US4] Implement `notify_user` handler in `IPCMessageHandler` — log `[NOTIFY]` FIRST; call `NotificationManager.notifyCustom(message:urgency:sessionId:)` AFTER log write; `urgency` mapping: `low` → sidebar badge only, `normal` → `UNUserNotificationCenter` + badge, `critical` → notification + badge + `NSApp.requestUserAttention(.criticalRequest)`; send `ack ok` (depends on T056, T031)
- [X] T061 [US4] Implement `request_user_input` handler in `IPCMessageHandler` — validate options count ≤ 3; add request to a `[UUID: (question, options, responseHandler)]` queue; if no dialog currently shown, dequeue and present; log `[USER_INPUT_REQUEST]`; present `NSAlert` as sheet on main window: title = question, buttons = options (or `NSTextField` accessory if no options); 5-minute `DispatchWorkItem` timeout; on user action (button click or text submit): log `[USER_INPUT_RESPONSE]`; call `responseHandler` with selected value or timeout error; send `input_response` back via `IPCListener`; dequeue next request if pending (depends on T056)
- [X] T062 [US4] Implement `ActivityPanelViewController` in `Sources/mymux/UI/ActivityPanelView.swift` — `NSViewController` for the right column; `NSTableView` (or `NSScrollView` + `NSStackView`) showing `ActivityLogEntry` rows formatted as `HH:mm:ss  <message>`; rows auto-height for multi-line messages; subscribe to GRDB `ValueObservation` filtered by `focusedTerminalId`; empty state labels: "No activity logged yet" (console selected, no entries) and "Select a console to see activity" (no console selected); exposed `func setFocusedTerminal(_ id: UUID?)` called by `MainSplitViewController` on selection change (depends on T053, T013)
- [X] T063 [US4] Wire activity toggle button in `TerminalAreaViewController` — "Activity" toolbar button shows/hides the right activity panel `NSSplitViewItem`; toggle does not affect terminal or sidebar; update `MainSplitViewController` to show/hide activity column; call `ActivityPanelViewController.setFocusedTerminal` when sidebar selection changes (depends on T062)
- [X] T064 [US4] Wire US4 end-to-end: update `AppDelegate` to start `IPCListener` on launch; pass `SQLiteStore` and `SessionManager` to `IPCMessageHandler`; connect sidebar selection → `ActivityPanelViewController.setFocusedTerminal`; confirm MCP config JSON is generated before session spawn with correct env vars (depends on T055, T056, T057, T058, T059, T060, T061, T063)

**Checkpoint**: US4 fully functional — all 5 MCP tools work end-to-end. Run `quickstart.md` §US4 validation.

---

## Phase 7: User Story 5 — Git Status and Shell Access (Priority: P5)

**Goal**: The sidebar shows git dirty indicators for sessions with known working directories;
developers can open a shell panel in the same directory alongside Claude.

**Independent Test**: Open session in dirty worktree → see amber name + diff stats → open shell
panel → verify CWD → close all tabs → panel collapses. See `quickstart.md` §US5.

### Tests for US5

- [X] T065 [P] Write `GitStatusCheckerTests` in `Tests/mymuxTests/Services/GitStatusCheckerTests.swift` — create temp git repo; make it dirty; verify `GitStatus` fields (isDirty, linesAdded, linesRemoved, commitsAhead); verify clean repo returns isDirty=false; verify missing working directory skips polling gracefully

### Implementation for US5

- [X] T066 [P] [US5] Implement `GitStatus` struct in `Sources/mymux/Models/GitStatus.swift` — `isDirty: Bool`, `linesAdded: Int`, `linesRemoved: Int`, `commitsAhead: Int`, `lastChecked: Date`; runtime-only (not persisted)
- [X] T067 [US5] Implement `GitStatusChecker` in `Sources/mymux/Services/GitStatusChecker.swift` — `var statuses: [UUID: GitStatus]` (keyed by terminal ID); background `DispatchQueue` (`.utility` QoS); `DispatchSourceTimer` firing every 10 seconds; for each terminal with a known `workingDirectory`: run `git status --porcelain`, `git diff --numstat HEAD`, `git rev-list --count @{u}..HEAD` via `Process`; parse output into `GitStatus`; log `[GIT_STATUS]` on success, `[GIT_ERROR]` on subprocess error; if `workingDirectory` path does not exist, skip silently; post `NSNotification` with updated status for sidebar refresh (depends on T065, T066)
- [X] T068 [US5] Update `SidebarViewController` to show git indicators in `Sources/mymux/UI/SidebarViewController.swift` — subscribe to `GitStatusChecker` notifications; in `outlineView(_:viewFor:item:)` for console rows: if `isDirty`, set name label text color to amber; append `+N -M` to row if `linesAdded > 0 || linesRemoved > 0`; append `N↑` if `commitsAhead > 0`; show nothing extra if clean (depends on T067)
- [X] T069 [US5] Implement `ShellTerminalPanelView` in `Sources/mymux/UI/ShellTerminalPanelView.swift` — `NSView` containing: custom tab bar `NSView` at top (tabs as `NSButton`s + "+" button + "×" close button per tab); `NSView` below tab bar hosting the active `LocalProcessTerminalView`; each tab owns a `LocalProcessTerminalView` running `$SHELL` (fallback `/bin/zsh`) in the working directory; tab naming: "zsh", "zsh (2)", etc.; "+" button creates a new shell tab; "×" closes tab, kills shell process, if last tab: post notification to collapse panel; tab switching swaps the visible `LocalProcessTerminalView`
- [X] T070 [US5] Wire shell panel toggle in `TerminalAreaViewController` in `Sources/mymux/UI/TerminalAreaViewController.swift` — "Shell" toolbar button shows/hides `ShellTerminalPanelView` below the main terminal (use `NSSplitView` for the center column, or constraint-based show/hide); hiding does NOT kill shell processes; showing restores panels in prior state; receive `ShellTerminalPanelView` last-tab-closed notification → collapse panel automatically; on console focus change: call `ShellTerminalPanelView.setWorkingDirectory(_:)` to update CWD for new shell tabs (depends on T069)
- [X] T071 [US5] Connect `GitStatusChecker` to `SessionManager` in `Sources/mymux/Services/SessionManager.swift` — `func setWorkingDirectory(_ path: String, for terminalId: UUID)`: update `workingDirectories[terminalId]`; notify `GitStatusChecker` to begin polling for this terminal ID (depends on T067, T057)

**Checkpoint**: US5 fully functional — git indicators appear in sidebar within 10 seconds; shell panel opens in correct directory; closing last tab collapses panel. Run `quickstart.md` §US5 validation.

---

## Phase N: Polish & Cross-Cutting Concerns

**Purpose**: Final quality, observability verification, and refinements across all user stories.

- [ ] T072 [P] Run full `quickstart.md` observability verification: confirm all structured log tags (`[STATE_CHANGE]`, `[IPC_MSG]`, `[DB_WRITE]`, `[NOTIFY]`, etc.) appear in Console.app output during normal operation; fix any missing log calls
- [ ] T073 [P] Add `NSApp.applicationShouldTerminateAfterLastWindowClosed` → return `true`; add window restoration suppression (disable `NSQuitAlwaysKeepsWindows`); ensure app quits cleanly on window close
- [ ] T074 [P] Handle edge case: `request_user_input` dialog queuing — write integration test in `Tests/mymuxTests/Integration/RequestUserInputQueueTests.swift`; send 3 simultaneous requests; verify FIFO ordering; verify second dialog only shown after first is resolved
- [ ] T075 [P] Handle missing `claude` CLI gracefully: in `SessionManager.spawnSession`, catch `ProcessError` on launch, mark console `displayStatus = .suspended`, show NSAlert "claude CLI not found — install it and restart the session"; log at ERROR level
- [ ] T076 [P] Add window minimum size constraint (800×600) in `WindowManager`; add autosave name `"mymux.mainWindow"` for macOS window state restoration
- [ ] T077 Audit all `try?` and silent catch blocks across all services — any swallowed error at a system boundary (PTY, SQLite, IPC socket) MUST be converted to a logged ERROR per Constitution Principle II; replace `try?` with `do { try ... } catch { log([DB_ERROR]...) }` where appropriate
- [ ] T078 Run all tests (`xcodebuild test`) — confirm 100% pass rate; document any skipped integration tests in code comments with reason

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies — can start immediately
- **Foundational (Phase 2)**: Depends on Setup completion — BLOCKS all user stories
- **US1 (Phase 3)**: Depends on Foundational complete
- **US2 (Phase 4)**: Depends on US1 complete (builds on sidebar + session management)
- **US3 (Phase 5)**: Depends on Foundational + US1 complete; independent of US2
- **US4 (Phase 6)**: Depends on Foundational + US1 complete; independent of US2/US3
- **US5 (Phase 7)**: Depends on Foundational + US1 + US4 (working directory set via MCP)
- **Polish (Final)**: Depends on all desired user stories complete

### User Story Dependencies

- **US1 (P1)**: Depends on Foundational only — the MVP
- **US2 (P2)**: Depends on US1 (CRUD extends US1 sidebar)
- **US3 (P3)**: Depends on US1 (suspend/restore session lifecycle)
- **US4 (P4)**: Depends on US1 (IPC + working directory feeds into session lifecycle)
- **US5 (P5)**: Depends on US4 (working directory reported via `set_working_directory` MCP tool)

### Within Each User Story

1. Write tests FIRST — confirm they FAIL
2. Implement utilities/models
3. Implement services
4. Implement UI
5. Wire end-to-end
6. Confirm tests PASS
7. Run quickstart.md checkpoint for this story

---

## Parallel Opportunities

### Within Foundational Phase

```bash
# Launch simultaneously (no shared dependencies):
Task: T008 WorkTrack model
Task: T009 Console model
Task: T010 ActivityLogEntry model
Task: T011 RingBuffer
Task: T012 ANSIStripper
Task: T017 WorkTrackTests
Task: T018 RingBufferTests
Task: T019 ANSIStripperTests
# Then sequentially:
Task: T013 SQLiteStore (depends on T008-T010)
Task: T021 SQLiteStoreTests (depends on T013)
```

### Within US1 Phase

```bash
# Write tests first (parallel):
Task: T022 PTYOutputMonitorTests
Task: T023 NotificationManagerTests

# Then implement (some parallel opportunities):
Task: T024 WorkshopTerminalView
Task: T025 TerminalContainerView
Task: T027 StatusDotView
Task: T028 ClaudeCommandBuilder
Task: T029 MCPConfigGenerator

# Then sequential chain:
Task: T026 PTYOutputMonitor (depends on T011, T012)
Task: T030 SessionManager.spawnSession (depends on T026, T028, T029)
Task: T031 NotificationManager (depends on T023)
Task: T032 NewTrackSheet (depends on T013)
Task: T033 SidebarViewController (depends on T027, T030, T032)
Task: T034 TerminalAreaViewController (depends on T025)
Task: T035 Wire end-to-end
```

### Within US4 Phase (most parallel-friendly)

```bash
# Write tests first (parallel):
Task: T052 IPCRoundTripTests
Task: T053 ActivityPanelTests

# MCP server and IPC listener (parallel, different files):
Task: T054 mymux-mcp-server/src/index.mjs
Task: T055 IPCListener

# Then sequential: T056 IPCMessageHandler → T057–T061 handlers in parallel
Task: T057 set_working_directory handler [P]
Task: T058 log_activity handler [P]
Task: T059 set_terminal_title handler [P]
Task: T060 notify_user handler [P]
Task: T061 request_user_input handler

# Parallel with handlers:
Task: T062 ActivityPanelViewController
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1: Setup
2. Complete Phase 2: Foundational (CRITICAL — blocks all stories)
3. Complete Phase 3: US1 (status detection + basic track/console creation)
4. **STOP and VALIDATE**: Run `quickstart.md` §US1 — status indicators, notifications
5. Demo: developer can see session status at a glance with macOS notifications

### Incremental Delivery

1. Setup + Foundational → Foundation ready
2. US1 → Status monitoring MVP → Validate → Demo
3. US2 → Full track/console management → Validate → Demo
4. US3 → Session persistence → Validate → Demo
5. US4 → MCP tools + activity panel → Validate → Demo
6. US5 → Git status + shell panel → Validate → Demo
7. Polish → Production-ready

### Suggested MVP Scope

**US1 only** is a fully demonstrable product: the developer sees session status
change in real time in the sidebar and receives macOS notifications — the core
value proposition — with 30 tasks completing the implementation.

---

## Notes

- `[P]` tasks = different files, no incomplete dependencies — safe to parallelize
- `[Story]` label maps every task to its user story for traceability
- Tests MUST be written first and confirmed failing (Constitution Principle I)
- All state-changing operations MUST log structured tags before side effects (Constitution Principle II)
- `worktreeName` on Console is IMMUTABLE after creation — do not update on title change
- `request_user_input` requests are FIFO-queued — one dialog at a time
- Notifications fire ONLY after the underlying DB write or log write completes
- Commit after each task or logical group; use task ID in commit message (e.g., `T026: PTYOutputMonitor state machine`)
