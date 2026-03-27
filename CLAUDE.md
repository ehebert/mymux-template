# mymux-template Development Guidelines

Auto-generated from all feature plans. Last updated: 2026-03-27

## Active Technologies

- Swift 5.9+ (Xcode 15+) (001-mymux-core-app)

## Project Structure

```text
src/
tests/
```

## Commands

# Add commands for Swift 5.9+ (Xcode 15+)

## Code Style

Swift 5.9+ (Xcode 15+): Follow standard conventions

## Recent Changes

- 001-mymux-core-app: Added Swift 5.9+ (Xcode 15+)

<!-- MANUAL ADDITIONS START -->
## mymux Architecture Notes

### Key Components
- `WorkshopTerminalView` — subclass of `LocalProcessTerminalView` (SwiftTerm); do NOT also conform container to `TerminalViewDelegate` (duplicate conformance causes undefined behavior)
- `PTYOutputMonitor` — 4096-byte ring buffer + 500ms DispatchSourceTimer + ANSI stripping → 5-state machine (active/thinking/waiting/suspended/completed)
- `IPCListener` — POSIX Unix domain socket at `/tmp/mymux-ipc.sock`; NDJSON (newline-delimited JSON); NOT Network.framework
- `SQLiteStore` — GRDB DatabasePool at `~/.mymux/mymux.db`; ValueObservation drives activity panel
- MCP server — bundled ESM JS (`Resources/mymux-mcp-server.mjs`), built with esbuild; 5 tools: `set_working_directory`, `log_activity`, `set_terminal_title`, `notify_user`, `request_user_input`

### Critical Constraints
- No App Sandbox (PTY requires POSIX forkpty)
- macOS 14.0+ only
- `worktreeName` on Console is IMMUTABLE after creation — never update it even when `name` changes
- Notifications MUST fire only after the underlying log/DB write completes (Constitution Principle II)
- Session display status (active/thinking/waiting) is runtime-only — never persisted

### Testing Strategy
- `PTYOutputMonitorTests` — test state machine with synthetic byte streams
- `SQLiteStoreTests` — use GRDB in-memory database (`:memory:`)
- `IPCRoundTripTests` — real Unix socket loopback test
- Manual acceptance via `specs/001-mymux-core-app/quickstart.md` checkpoints

### Observability Log Tags
`[STATE_CHANGE]` `[PROMPT_DETECTED]` `[PROCESS_EXIT]` `[DB_WRITE]` `[DB_ERROR]`
`[IPC_CONNECT]` `[IPC_MSG]` `[IPC_RESPONSE]` `[IPC_DISCONNECT]` `[IPC_ERROR]`
`[NOTIFY]` `[SET_WD]` `[GIT_STATUS]` `[GIT_ERROR]` `[USER_INPUT_REQUEST]` `[USER_INPUT_RESPONSE]`
<!-- MANUAL ADDITIONS END -->
