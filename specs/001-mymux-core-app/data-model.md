# Data Model: mymux — Multi-Session Claude Code Orchestrator

**Phase**: 1 — Design
**Date**: 2026-03-27
**Branch**: `001-mymux-core-app`

---

## Persistence Boundary

All entities below are divided into two layers:

| Layer | Storage | Lifetime |
|-------|---------|----------|
| **Persisted** | SQLite at `~/.mymux/mymux.db` | Survives app quit and restart |
| **Runtime-only** | In-memory (SessionManager / PTYOutputMonitor) | Session lifetime only; reconstructed on restart |

---

## Entity: WorkTrack

Represents a named logical grouping of Claude Code sessions around a project
or feature. The organizational unit visible as a collapsible section in the
sidebar.

**Persisted fields**:

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `id` | UUID (TEXT) | PRIMARY KEY | Stable identifier; never changes |
| `name` | TEXT | NOT NULL, len > 0 | Display name shown in sidebar |
| `repoPath` | TEXT | NULLABLE | Absolute path to repository root |
| `branch` | TEXT | NULLABLE | Git branch name (display only) |
| `contextNotes` | TEXT | NOT NULL, default "" | Free-form context for system prompt |
| `status` | TEXT | NOT NULL, `"active"` or `"archived"`, default `"active"` | Soft-delete via `"archived"` |
| `createdAt` | TEXT | NOT NULL | ISO 8601 timestamp |
| `updatedAt` | TEXT | NOT NULL | ISO 8601 timestamp |

**Relationships**:
- Has zero or more `Console` records (CASCADE DELETE on track delete)

**Validation rules**:
- `name` MUST be non-empty before insert
- `repoPath`, if provided, MUST be an absolute path (starts with `/`)
- `status` MUST be one of `"active"` or `"archived"`

**State transitions**:
```
created → active (default)
active  → archived (soft delete — not shown in sidebar)
```

---

## Entity: Console (Terminal Session)

Represents a single Claude Code terminal session belonging to a work track.
The leaf-level item in the sidebar outline view.

**Persisted fields**:

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `id` | UUID (TEXT) | PRIMARY KEY | Stable terminal identifier; used in MCP configs and IPC handshake |
| `trackId` | UUID (TEXT) | NOT NULL, FK → work_tracks(id) CASCADE DELETE | Parent track |
| `name` | TEXT | NOT NULL, len > 0 | Display name (mutable via `set_terminal_title`) |
| `worktreeName` | TEXT | NOT NULL | Kebab-case derivative of original `name`; IMMUTABLE after creation; used for `--worktree` flag |
| `runtimeStatus` | TEXT | NOT NULL, `"live"` \| `"suspended"` \| `"completed"`, default `"live"` | Persisted session lifecycle state |
| `createdAt` | TEXT | NOT NULL | ISO 8601 |
| `lastAccessedAt` | TEXT | NULLABLE | ISO 8601; updated when console is focused |

**Runtime-only fields** (NOT persisted):

| Field | Type | Description |
|-------|------|-------------|
| `displayStatus` | `DisplayStatus` enum | `active`, `thinking`, `waiting` — derived from PTY output; reset to `suspended` on restart |
| `workingDirectory` | String? | Absolute path reported by Claude via `set_working_directory`; nil until reported |

**DisplayStatus enum**:
```
case active      // PTY produced output within ~1 second
case thinking    // Silent >~1s; no prompt pattern detected
case waiting     // Silent + prompt pattern detected; triggers notification
case suspended   // Process exited or app-quit mark
case completed   // Session ended with explicit success signal
```

**Relationships**:
- Belongs to one `WorkTrack` (via `trackId`)
- Has zero or more `ActivityLogEntry` records (CASCADE DELETE on console delete)

**Validation rules**:
- `worktreeName` MUST be set at creation and MUST NOT change thereafter
- `runtimeStatus` transitions: `live` → `suspended`, `live` → `completed`,
  `suspended` → `live` (on restart)
- `name` may be updated (via `set_terminal_title`); `worktreeName` is unchanged

**Key derivation — worktreeName**:
`"Auth Refactor"` → `"auth-refactor"` (lowercase, spaces → hyphens, strip
non-alphanumeric except hyphens)

---

## Entity: ActivityLogEntry

A timestamped message recorded by a Claude Code session via the `log_activity`
MCP tool. Displayed in the activity panel for the focused console.

**Persisted fields**:

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `id` | UUID (TEXT) | PRIMARY KEY | |
| `terminalId` | UUID (TEXT) | NOT NULL, FK → terminals(id) CASCADE DELETE | Parent console |
| `message` | TEXT | NOT NULL, len > 0 | Activity message from Claude |
| `createdAt` | TEXT | NOT NULL | ISO 8601; displayed as `HH:mm:ss` in panel |

**Relationships**: Belongs to one `Console`.

**Notes**:
- Entries are append-only; no update or delete (except cascade on console delete).
- The activity panel uses GRDB `ValueObservation` on this table, filtered
  by `terminalId`, ordered by `createdAt` ASC.
- Entries are displayed as: `HH:mm:ss  <message>` with multi-line support.

---

## Database Schema (SQLite)

```sql
-- Migration 1: initial schema

CREATE TABLE work_tracks (
    id              TEXT PRIMARY KEY NOT NULL,
    name            TEXT NOT NULL,
    repoPath        TEXT,
    branch          TEXT,
    contextNotes    TEXT NOT NULL DEFAULT '',
    status          TEXT NOT NULL DEFAULT 'active'
                        CHECK (status IN ('active', 'archived')),
    createdAt       TEXT NOT NULL,
    updatedAt       TEXT NOT NULL
);

CREATE TABLE terminals (
    id              TEXT PRIMARY KEY NOT NULL,
    trackId         TEXT NOT NULL REFERENCES work_tracks(id) ON DELETE CASCADE,
    name            TEXT NOT NULL,
    worktreeName    TEXT NOT NULL,
    runtimeStatus   TEXT NOT NULL DEFAULT 'live'
                        CHECK (runtimeStatus IN ('live', 'suspended', 'completed')),
    createdAt       TEXT NOT NULL,
    lastAccessedAt  TEXT
);

CREATE TABLE activity_log (
    id          TEXT PRIMARY KEY NOT NULL,
    terminalId  TEXT NOT NULL REFERENCES terminals(id) ON DELETE CASCADE,
    message     TEXT NOT NULL,
    createdAt   TEXT NOT NULL
);

CREATE INDEX idx_terminals_trackId ON terminals(trackId);
CREATE INDEX idx_activity_log_terminalId ON activity_log(terminalId);
CREATE INDEX idx_activity_log_terminalId_createdAt
    ON activity_log(terminalId, createdAt);
```

---

## Runtime State: SessionManager

The `SessionManager` is the authority for all in-memory session state. It
owns the live `TerminalContainerView` instances and maintains two dictionaries:

```swift
// Terminal ID → live view (nil if suspended)
var terminalViews: [UUID: TerminalContainerView]

// Terminal ID → working directory (nil until reported via set_working_directory)
var workingDirectories: [UUID: String]
```

These are not persisted. On restart, `terminalViews` starts empty (sessions
rebuild lazily on user demand) and `workingDirectories` is empty (repopulated
within seconds when Claude calls `set_working_directory`).

---

## Runtime State: PTYOutputMonitor (per Console)

Each live console has one `PTYOutputMonitor` instance:

```swift
struct PTYOutputMonitorState {
    var ringBuffer: RingBuffer       // 4096 bytes, circular
    var lastOutputTimestamp: Date    // Updated on every byte received
    var currentDisplayStatus: DisplayStatus
    var timer: DispatchSourceTimer   // 500ms interval on background queue
}
```

The monitor is created when a session is started and torn down when it exits
or is suspended. It is never persisted.

---

## GitStatus (per Console, runtime-only)

```swift
struct GitStatus {
    var isDirty: Bool       // true if worktree has uncommitted changes
    var linesAdded: Int     // from git diff --numstat HEAD
    var linesRemoved: Int   // from git diff --numstat HEAD
    var commitsAhead: Int   // from git rev-list --count @{u}..HEAD
    var lastChecked: Date
}
```

Stored in `GitStatusChecker` keyed by terminal ID. Not persisted.
