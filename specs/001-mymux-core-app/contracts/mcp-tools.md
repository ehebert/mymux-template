# Contract: MCP Tools

**Layer**: Claude Code session → mymux app (via Node.js MCP server)
**Transport**: MCP stdio protocol (Claude Code ↔ Node.js server), then NDJSON
over Unix domain socket (Node.js server ↔ mymux app)
**Date**: 2026-03-27

---

## Overview

Exactly 5 MCP tools are exposed to each Claude Code session. All tools are
scoped to the calling session via `MYMUX_TERMINAL_ID` injected into the MCP
server's environment. The session MUST NOT call tools on behalf of other
sessions.

The MCP server namespace is `mcp__mymux__*`. Claude Code sessions are launched
with `--allowedTools "mcp__mymux__*"` to restrict tool access.

---

## Tool 1: `set_working_directory`

**Purpose**: Claude reports its actual worktree directory. This is the FIRST
tool Claude MUST call on every session start and restart.

**Schema**:
```json
{
  "name": "set_working_directory",
  "description": "Report this session's actual working directory path. Call this first on every session start.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "path": {
        "type": "string",
        "description": "Absolute path to the session's working directory"
      }
    },
    "required": ["path"]
  }
}
```

**IPC message** (Node.js → app):
```json
{"type": "set_working_directory", "req_id": "<uuid>", "terminal_id": "<uuid>", "path": "/abs/path"}
```

**App response**:
```json
{"type": "ack", "req_id": "<uuid>", "status": "ok"}
```

**Side effects**:
- `SessionManager.workingDirectories[terminalId]` is updated.
- `GitStatusChecker` begins polling for this terminal.
- Shell panel opens in this directory on next activation.

**Observability**: `[SET_WD] sessionId=<uuid> path=<path>`

**Error cases**:
- `path` is not an absolute path → app responds `{"status": "error", "message": "path must be absolute"}`
- Path does not exist on disk → app accepts it anyway (git polling will skip
  gracefully; non-blocking best-effort)

---

## Tool 2: `log_activity`

**Purpose**: Record a timestamped milestone or status message in the app's
activity panel.

**Schema**:
```json
{
  "name": "log_activity",
  "description": "Record a timestamped activity entry visible in the mymux activity panel.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "message": {
        "type": "string",
        "description": "The activity message to record (max 1000 characters)"
      }
    },
    "required": ["message"]
  }
}
```

**IPC message**:
```json
{"type": "log_activity", "req_id": "<uuid>", "terminal_id": "<uuid>", "message": "Completed auth refactor phase 1"}
```

**App response**:
```json
{"type": "ack", "req_id": "<uuid>", "status": "ok"}
```

**Side effects**:
- Inserts a new `ActivityLogEntry` row in SQLite.
- `ValueObservation` on the activity panel refreshes automatically.

**Observability**: `[DB_WRITE] op=insert table=activity_log id=<uuid>`

**Constraints**:
- `message` MUST be non-empty.
- `message` longer than 1000 characters is truncated to 1000 with `…` suffix.

---

## Tool 3: `set_terminal_title`

**Purpose**: Update the session's display name in the sidebar as the task
evolves.

**Schema**:
```json
{
  "name": "set_terminal_title",
  "description": "Update this session's display name in the mymux sidebar.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "title": {
        "type": "string",
        "description": "New display name for this terminal session"
      }
    },
    "required": ["title"]
  }
}
```

**IPC message**:
```json
{"type": "set_terminal_title", "req_id": "<uuid>", "terminal_id": "<uuid>", "title": "Auth Refactor — Testing Phase"}
```

**App response**:
```json
{"type": "ack", "req_id": "<uuid>", "status": "ok"}
```

**Side effects**:
- Updates `terminals.name` in SQLite.
- Sidebar row refreshes to show new name.
- `worktreeName` is NOT changed (it is immutable after creation).

**Constraints**: `title` MUST be non-empty.

---

## Tool 4: `notify_user`

**Purpose**: Send a notification to the developer. Three urgency levels
control how aggressively the developer is interrupted.

**Schema**:
```json
{
  "name": "notify_user",
  "description": "Send a notification to the developer.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "message": {
        "type": "string",
        "description": "Notification message text"
      },
      "urgency": {
        "type": "string",
        "enum": ["low", "normal", "critical"],
        "default": "normal",
        "description": "low=sidebar badge only; normal=macOS notification+badge; critical=macOS notification+badge+dock bounce"
      }
    },
    "required": ["message"]
  }
}
```

**IPC message**:
```json
{"type": "notify_user", "req_id": "<uuid>", "terminal_id": "<uuid>", "message": "Auth refactor complete", "urgency": "normal"}
```

**App response**:
```json
{"type": "ack", "req_id": "<uuid>", "status": "ok"}
```

**Side effects by urgency**:

| Urgency | Sidebar badge | macOS notification | Dock bounce |
|---------|---------------|--------------------|-------------|
| `low` | ✅ | ❌ | ❌ |
| `normal` (default) | ✅ | ✅ (UNUserNotificationCenter) | ❌ |
| `critical` | ✅ | ✅ | ✅ (criticalRequest) |

**Observability**: Notification logged BEFORE firing:
`[NOTIFY] sessionId=<uuid> urgency=<level> message=<msg>`
Notification fires only after log write completes (Constitution Principle II).

---

## Tool 5: `request_user_input`

**Purpose**: Present a native macOS dialog and block until the developer
responds (or a 5-minute timeout elapses).

**Schema**:
```json
{
  "name": "request_user_input",
  "description": "Present a native dialog to the developer and wait for their response.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "question": {
        "type": "string",
        "description": "The question or prompt to display to the developer"
      },
      "options": {
        "type": "array",
        "items": {"type": "string"},
        "maxItems": 3,
        "description": "Optional list of button labels (up to 3). If omitted, a text input field is shown."
      }
    },
    "required": ["question"]
  }
}
```

**IPC message**:
```json
{"type": "request_user_input", "req_id": "<uuid>", "terminal_id": "<uuid>", "question": "Should I squash commits?", "options": ["Yes", "No", "Ask me later"]}
```

**App response (success)**:
```json
{"type": "input_response", "req_id": "<uuid>", "status": "ok", "response": "Yes"}
```

**App response (timeout)**:
```json
{"type": "input_response", "req_id": "<uuid>", "status": "error", "message": "Request timed out after 5 minutes"}
```

**App response (dismissed)**:
```json
{"type": "input_response", "req_id": "<uuid>", "status": "error", "message": "Dialog dismissed by user"}
```

**Side effects**:
- Terminal's sidebar row gets an attention indicator.
- A macOS notification fires (urgency: normal).
- An `NSAlert` sheet is presented on the main window.
- IPC response is sent back to the MCP server only after the user responds
  or the 5-minute timer fires.

**Queuing**: Multiple simultaneous `request_user_input` calls from different
sessions are queued; one dialog is shown at a time. The queue is FIFO.

**Constraints**:
- If `options` is provided, it MUST contain 1–3 items.
- If `options` is omitted, an `NSTextField` accessory view is shown; the
  developer's typed text is returned as `response`.

**Observability**: `[USER_INPUT_REQUEST] sessionId=<uuid> reqId=<id> hasOptions=<bool>`
and `[USER_INPUT_RESPONSE] sessionId=<uuid> reqId=<id> status=<ok|timeout|dismissed>`
