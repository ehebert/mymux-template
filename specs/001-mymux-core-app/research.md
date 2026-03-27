# Research: mymux — Multi-Session Claude Code Orchestrator

**Phase**: 0 — Resolve unknowns before design
**Date**: 2026-03-27
**Branch**: `001-mymux-core-app`

---

## Decision 1: Terminal Emulation Library

**Decision**: Use SwiftTerm's `LocalProcessTerminalView` exclusively.

**Rationale**: `LocalProcessTerminalView` is a `LocalProcessTerminalView`
subclass of `TerminalView` that internally manages PTY pair creation via
`forkpty()`, child process spawning, I/O bridging, SIGWINCH on resize, and
CoreText rendering. This eliminates the need to implement any of those
components. The alternative (`TerminalView` with manual PTY wiring) provides
no benefit since we always want managed PTY lifecycle.

**Critical gotcha**: `LocalProcessTerminalView` already conforms to
`TerminalViewDelegate` internally. Do NOT also conform the container class to
`TerminalViewDelegate` — this creates duplicate conformance and undefined
behavior. Use two mechanisms instead:
1. Subclass `LocalProcessTerminalView` (as `WorkshopTerminalView`) and
   override `send(data:)` to intercept outgoing bytes for the PTY monitor.
2. Implement `LocalProcessTerminalViewDelegate` on the container for process
   lifecycle events (started, terminated).

**Alternatives considered**:
- Raw PTY + custom terminal parser: ~10k+ lines, maintenance-prohibitive.
- WebView-based (xterm.js): requires WebKit overhead and a JavaScript bridge;
  violates Principle III (Native Platform Idioms).

---

## Decision 2: PTY Output Monitoring & State Machine

**Decision**: Per-session `PTYOutputMonitor` with a 4096-byte ring buffer,
`lastOutputTimestamp`, and a `DispatchSourceTimer` firing every 500ms.

**Rationale**: Terminal output arrives as a stream of bytes with no natural
"message" boundary. A ring buffer over the most recent bytes is sufficient for
prompt detection without unbounded memory growth. A 500ms timer is the
minimum polling granularity that keeps CPU overhead negligible while remaining
perceptible to users.

**State machine**:
```
                   ┌─────────────────────────────────┐
                   ▼                                 │
             [Suspended] ──restart──▶ [Active]       │
                                        │            │
                              output    │   silence  │
                              recent    │   >~1s     │
                                        ▼            │
                                    [Thinking]       │
                                        │            │
                              prompt    │   output   │
                              detected  │   resumes  │
                                        ▼            │
                                    [Waiting] ───────┘
                                        │
                              process   │
                              exits     │
                                        ▼
                                   [Suspended]
```

**Prompt detection**: After ANSI escape stripping, match trailing bytes
against 8 prompt patterns using NSRegularExpression. Patterns are compiled
once and reused across evaluations.

**ANSI stripping**: Regex `\x1B(\[[0-9;]*[mGKHJA-Z]|\(B)` covers the
overwhelming majority of escape sequences in Claude Code output. Strip before
prompt matching.

**Observability signals emitted** (Gate Q2 compliance):
- State transition logged: `[STATE_CHANGE] sessionId=<uuid> trackId=<uuid> from=<old> to=<new> ts=<iso8601>`
- Prompt detected logged: `[PROMPT_DETECTED] sessionId=<uuid> pattern=<matched>`
- Process exit logged: `[PROCESS_EXIT] sessionId=<uuid> exitCode=<n>`

---

## Decision 3: Persistence Layer

**Decision**: GRDB.swift DatabasePool at `~/.mymux/mymux.db`.

**Rationale**: GRDB provides:
- Type-safe record protocol (`DatabaseRecord`) — Swift structs map directly
  to SQL rows.
- `ValueObservation` — reactive query subscriptions that drive the activity
  panel in real time without polling.
- Schema migration support (`DatabaseMigrator`) — safe schema evolution.
- Thread-safe concurrent reads via `DatabasePool`.

**Schema migration strategy**: Numbered migrations in `SQLiteStore`. Each
migration is additive; destructive changes use a new numbered migration.
Migration 1 creates the three tables: `work_tracks`, `terminals`,
`activity_log`.

**In-memory state justification**:
- `displayStatus` (active/thinking/waiting): Derived at runtime from PTY
  output; cannot be meaningfully restored from disk because the terminal
  process no longer exists after restart. On restore, all sessions show
  `suspended` (the only persisted state), which is correct.
- `workingDirectory`: Reported by Claude via `set_working_directory` on each
  session start (including restarts, via SessionStart hook). Persisting it
  risks stale paths after directory renames. Re-established within seconds
  of session start.

**Observability signals**:
- Write operations log: `[DB_WRITE] op=<insert|update|delete> table=<name> id=<uuid>`
- Write failures log at ERROR: `[DB_ERROR] op=<op> table=<name> error=<msg>`
- Persistence failures surface to user via NSAlert (silent data loss is
  prohibited — Constitution Principle IV).

---

## Decision 4: IPC Architecture — Unix Domain Socket with NDJSON

**Decision**: POSIX Unix domain socket at `/tmp/mymux-ipc.sock`, single
shared socket for all sessions. NDJSON wire protocol with `req_id` correlation.

**Rationale**:
- A single shared socket avoids per-session socket lifecycle complexity.
  Each connection identifies itself via `hello` handshake (`terminal_id`).
- POSIX sockets (not Network.framework) are required because the MCP server
  is a Node.js subprocess that uses Node's `net` module — Network.framework
  is Swift-only.
- NDJSON (newline-delimited JSON) is trivially parseable in both Swift and
  Node.js, requires no framing protocol, and is human-readable for debugging.

**Connection lifecycle**:
1. App starts IPCListener on launch; binds and listens on socket path.
2. MCP server (Node.js) connects on first tool invocation.
3. `hello` handshake establishes `terminal_id` → connection mapping.
4. App maintains a `[UUID: FileDescriptor]` map for response routing.
5. On connection close, app removes the mapping; no reconnect logic needed
   (MCP server reconnects naturally on next tool call).

**Observability signals**:
- Connection events: `[IPC_CONNECT] terminalId=<uuid>`
- Message receipt: `[IPC_MSG] terminalId=<uuid> type=<type> reqId=<id>`
- Error: `[IPC_ERROR] terminalId=<uuid> error=<msg>`

---

## Decision 5: MCP Server Bundling

**Decision**: Single JavaScript file (`mymux-mcp-server.mjs`) bundled via
esbuild into ESM format, stored in `mymux-mcp-server/dist/`, copied to app
`Resources/` via Xcode build phase.

**Rationale**: The MCP SDK (`@modelcontextprotocol/sdk`) requires Node.js.
ESM format (`--format=esm`) is required for top-level `await` (used for the
Unix socket connection setup). A single bundled file eliminates `node_modules`
from the app bundle and makes the server self-contained.

**Per-terminal MCP config**: Written to `/tmp/mymux-mcp/mcp-<terminal-id>.json`
by `MCPConfigGenerator` before each session launch. The config points to the
bundled server with env vars `MYMUX_TERMINAL_ID` and `MYMUX_SOCKET_PATH`.
Temp directory is cleared on app launch.

**esbuild command**:
```bash
esbuild src/index.mjs --bundle --platform=node --format=esm \
  --outfile=dist/mymux-mcp-server.mjs
```

---

## Decision 6: Git Status Polling

**Decision**: Background `DispatchQueue` (`.utility` priority), timer fires
every 10 seconds, runs `git status --porcelain`, `git diff --numstat HEAD`,
and `git rev-list --count @{u}..HEAD` as subprocesses.

**Rationale**: Git operations can block on network-mounted directories.
Running on a utility-priority queue isolates the UI from stalls. 10 seconds
is the spec-mandated maximum refresh interval.

**Scope**: Only terminals where `workingDirectory` is known (reported via
`set_working_directory`). If unknown, no git indicator is shown. Terminals
whose working directory path no longer exists are silently skipped (no error
surfaced — git checks are best-effort status display, not blocking operations).

**Observability signals**:
- Result logged: `[GIT_STATUS] sessionId=<uuid> dirty=<bool> added=<n> removed=<n> ahead=<n>`
- Subprocess error: `[GIT_ERROR] sessionId=<uuid> error=<msg>`

---

## Decision 7: Notification Architecture

**Decision**: `UNUserNotificationCenter` for OS notifications; `NSApp.dockTile`
for dock badge; `NSApp.requestUserAttention(.criticalRequest)` for dock bounce
on critical urgency.

**Constitution compliance (Principle II)**: Notifications MUST only fire
after the underlying state change has been durably written to the database
(for waiting-state transitions) or logged (for MCP-initiated notifications).
The notification call is placed AFTER the `try db.write { ... }` or
`logger.log(...)` completes — no fire-and-forget ordering.

**Dock badge**: Shows total count of all sessions in "waiting" state across
all tracks. Updated on every state transition that changes the waiting count.

---

## Decision 8: Session Restart Mechanism

**Decision**: On restart, launch `claude --continue --worktree <name>` in the
track's `repoPath`. The worktree name is the kebab-case derivative of the
console's display name (`"Auth Refactor"` → `"auth-refactor"`).

**Why worktree name is key**: Claude Code uses the `--worktree` flag to locate
and resume the correct conversation state. The name must be stable across
restarts — it is stored in the `terminals.worktreeName` column and never
changes after creation (even if the display name is updated via
`set_terminal_title`, which updates `name` but not `worktreeName`).

**SessionStart hook**: A hook registered in `~/.claude/settings.json` causes
Claude to automatically call `set_working_directory` on session start AND
resume — ensuring the working directory is re-established without Claude
needing to remember to do it.
