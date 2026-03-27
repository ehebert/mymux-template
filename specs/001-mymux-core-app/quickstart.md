# Quickstart: mymux — Build and Validation Guide

**Branch**: `001-mymux-core-app`
**Date**: 2026-03-27

This guide walks through building mymux from source and validating each user
story independently. Use these checkpoints to verify implementation as each
phase completes.

---

## Prerequisites

- macOS 14.0 (Sonoma) or later
- Xcode 15+ with Command Line Tools installed
- Node.js 20+ (`node --version` should print `v20.x` or later)
- `claude` CLI installed and on PATH (`claude --version`)
- esbuild installed: `npm install -g esbuild`

---

## Build Steps

### Step 1: Build the MCP Server

```bash
cd mymux-mcp-server
npm install
esbuild src/index.mjs --bundle --platform=node --format=esm \
  --outfile=dist/mymux-mcp-server.mjs
```

Verify: `dist/mymux-mcp-server.mjs` exists and is non-empty.

### Step 2: Copy MCP Server to App Resources

This should be automated via an Xcode build phase script:

```bash
cp mymux-mcp-server/dist/mymux-mcp-server.mjs \
  "mymux/Resources/mymux-mcp-server.mjs"
```

### Step 3: Build the macOS App

In Xcode: Product → Build (⌘B), or:

```bash
xcodebuild -scheme mymux -configuration Debug build
```

Verify: App builds without errors or warnings treated as errors.

### Step 4: Run Tests

```bash
xcodebuild test -scheme mymux -destination 'platform=macOS'
```

Expected: All unit tests pass. Key test suites:
- `PTYOutputMonitorTests` — state machine and prompt detection
- `ANSIStripperTests` — ANSI escape removal correctness
- `SQLiteStoreTests` — CRUD and ValueObservation with in-memory DB
- `IPCRoundTripTests` — hello handshake + message round trip

---

## Validation Checkpoints (by User Story)

### US1 — Real-Time Session Status

1. Launch mymux.
2. Create a work track named "Test Track" (no repo path required).
3. Add a console to the track — a new Claude Code session starts.
4. **Observe**: Sidebar shows green ● (active) while Claude initializes.
5. Wait for Claude to finish starting — sidebar transitions to blue pulsing
   (thinking) within 1 second of silence.
6. At Claude's prompt (`>`), **observe**: sidebar shows amber `[!]` (waiting).
7. **Observe**: A macOS notification fires with a message about the session.
8. **Observe**: Dock icon shows badge count of `1`.
9. Type a response to Claude — **observe**: sidebar returns to green (active)
   within 1 second.

**Pass criteria**: All 9 observations confirmed without any manual intervention
beyond the initial setup.

---

### US2 — Work Track & Console Management

1. Create two tracks: "Feature A" and "Feature B".
2. Add one console to each track.
3. **Verify**: Both tracks appear as collapsible sections; consoles appear as
   child rows.
4. Drag the console from "Feature A" to "Feature B".
5. **Verify**: Console is now under "Feature B"; "Feature A" is empty.
6. Right-click the console → "Delete Console" → confirm.
7. **Verify**: Console removed from sidebar; terminal process has ended.
8. Right-click "Feature B" → "Delete Track" → confirm.
9. **Verify**: "Feature B" and all remaining consoles are removed.

**Pass criteria**: All 9 steps complete without data inconsistency or crash.

---

### US3 — Session Persistence

1. Create a track named "Persist Test" and add a console.
2. Let Claude start and report its working directory.
3. Quit the app (⌘Q).
4. Relaunch the app.
5. **Verify**: "Persist Test" track and its console appear with gray ◌
   (suspended) indicator.
6. Click the suspended console — **verify**: "Session Suspended" placeholder
   with "Restart" button is shown (not a terminal).
7. Click "Restart".
8. **Verify**: A new Claude Code session starts; `--continue` flag is used;
   Claude resumes prior conversation (check terminal output for continuation
   context).
9. **Verify**: Activity log entries from the prior session are still visible
   in the activity panel.

**Pass criteria**: Steps 5–9 all confirmed; no data loss; Claude resumes
prior conversation context.

---

### US4 — Claude Reports Activity and Requests Input

*Requires a Claude session with MCP tools connected.*

1. Open a console and wait for Claude to connect (working directory reported).
2. Ask Claude to call `log_activity` with a test message (e.g., "Testing
   activity logging").
3. **Verify**: Entry appears in the right-side activity panel within 1 second,
   with correct `HH:mm:ss` timestamp.
4. Switch to a different console — **verify**: activity panel shows that
   console's entries (or "No activity logged yet").
5. Ask Claude to call `notify_user` with message "Test notification".
6. **Verify**: macOS notification appears with the message; sidebar shows a
   badge on the session row.
7. Ask Claude to call `request_user_input` with question "Should I proceed?"
   and options `["Yes", "No"]`.
8. **Verify**: Native dialog appears with the question and two buttons.
9. Click "Yes" — **verify**: Claude receives the response and continues.
10. Ask Claude to call `set_terminal_title` with "Updated Title".
11. **Verify**: Sidebar row shows "Updated Title" within 1 second.

**Pass criteria**: All 11 steps confirmed.

---

### US5 — Git Status and Shell Access

*Requires a console with a known working directory in a git repository.*

1. Open a console in a track with a repo path configured.
2. Wait for Claude to call `set_working_directory`.
3. Make a change to a file in the repo (e.g., `touch test-dirty-file`).
4. **Verify**: Within 10 seconds, the console's sidebar row name turns amber
   and shows `+0 -0` (or appropriate diff counts).
5. Add some content to the file — **verify**: `+N -M` counts update on next
   poll.
6. Click the shell panel toggle button in the toolbar.
7. **Verify**: Shell panel opens below the terminal; shell starts in the
   session's working directory (confirm with `pwd`).
8. Click "+" in the shell tab bar — **verify**: second shell tab opens.
9. Click the shell panel toggle to hide it — **verify**: panel closes; shell
   processes continue (not killed).
10. Toggle shell panel open again — **verify**: both shell tabs are still alive
    (run `echo hello` in each).
11. Close both shell tabs — **verify**: panel collapses automatically.

**Pass criteria**: All 11 steps confirmed.

---

## Observability Verification

After completing the above checkpoints, review the app's structured log
output (captured via Console.app or redirected to a file) and confirm:

- `[STATE_CHANGE]` entries appear for every session state transition.
- `[IPC_MSG]` entries appear for every MCP tool call.
- `[DB_WRITE]` entries appear for every insert/update.
- `[NOTIFY]` entries appear BEFORE the corresponding macOS notifications.
- No `[IPC_ERROR]` or `[DB_ERROR]` entries for normal operations.

This verification satisfies Constitution Principle II (Observability by Design)
compliance check.
