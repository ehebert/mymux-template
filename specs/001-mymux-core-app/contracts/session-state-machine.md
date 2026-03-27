# Contract: Session State Machine

**Layer**: `PTYOutputMonitor` internal state → Sidebar UI + Notification system
**Date**: 2026-03-27

---

## States

| State | Meaning | Visual |
|-------|---------|--------|
| `active` | PTY produced output within the last ~1 second | Green filled circle ● |
| `thinking` | Silence >~1s; no prompt pattern in recent output | Blue pulsing circle |
| `waiting` | Silence + prompt pattern detected in recent output | Amber circle + `[!]` badge |
| `suspended` | Child process exited, was killed, or marked on app quit | Gray circle ◌ |
| `completed` | Task finished successfully (explicit signal or pattern) | Dim checkmark ✓ |

`active`, `thinking`, and `waiting` are **display states** (runtime-only,
not persisted). `suspended` and `completed` map to `runtimeStatus` in SQLite.

---

## Transitions

```
                         output byte
              ┌──────────────────────────────────────┐
              │                                      ▼
         [suspended] ─── restart ───▶ [active] ──── silence >~1s ──▶ [thinking]
              ▲                          ▲                                │
              │                          │         output byte            │
              │                    output byte     (reactivation)         │
              │                          │                                ▼
              │                          └──────────────────────── [thinking]
              │                                                          │
              │                                               prompt pattern
              │                                               detected    │
              │                                                           ▼
              │                                                      [waiting]
              │                                                          │
              └──────────────── process exits ───────────────────────────┘
                                     OR
              └──────────────── app quit ────────────────────────────────┘
```

---

## Transition Rules

### → `active`

**Trigger**: Any byte arrives from the PTY.
**Action**: Update `lastOutputTimestamp`. If current state is not `active`,
transition to `active` and update sidebar.

### → `thinking`

**Trigger**: Timer fires (500ms interval) AND `now - lastOutputTimestamp > 1.0s`
AND no prompt pattern found in trailing ring buffer content.
**Action**: Transition to `thinking`. Update sidebar.

### → `waiting`

**Trigger**: Timer fires AND `now - lastOutputTimestamp > 1.0s` AND ANSI-stripped
trailing bytes match one of the 8 prompt patterns.
**Action**:
1. Transition to `waiting`.
2. Write structured log: `[STATE_CHANGE] sessionId=<uuid> from=thinking to=waiting ts=<iso8601>`
3. Update sidebar (amber indicator + `[!]` badge on session row).
4. Update track header badge count.
5. Increment dock badge count.
6. Fire macOS notification (via `UNUserNotificationCenter`).

**Note**: Steps 2–6 are sequenced — the log write MUST complete before the
notification fires (Constitution Principle II: Observability by Design).

### → `suspended`

**Trigger A** (process exit): `LocalProcessTerminalViewDelegate.processTerminated()`
fires.
**Trigger B** (app quit): `applicationWillTerminate` marks all `live` sessions.

**Action**:
1. Write log: `[STATE_CHANGE] sessionId=<uuid> from=<prev> to=suspended`
2. Update `terminals.runtimeStatus = 'suspended'` in SQLite.
3. Update sidebar (gray circle).
4. Decrement dock badge count (if was `waiting`).
5. Stop `PTYOutputMonitor` timer and release ring buffer.

### → `completed`

**Trigger**: Session sends explicit completion signal (future: could be a
specific PTY output pattern or explicit MCP call).
**Action**: Same as `suspended` but writes `runtimeStatus = 'completed'` and
shows dim checkmark.

### → `active` from `suspended` (restart)

**Trigger**: Developer clicks "Restart" button on the suspended session view.
**Action**:
1. Create new `TerminalContainerView` for this `Console` record.
2. Launch `claude --continue --worktree <worktreeName>` via `SessionManager`.
3. Update `runtimeStatus = 'live'` in SQLite.
4. Set display state to `active`.
5. Initialize new `PTYOutputMonitor` for the session.

---

## Prompt Patterns

Evaluated by `PTYOutputMonitor` after ANSI stripping via `ANSIStripper`.
Patterns are compiled once as `NSRegularExpression` instances and reused.

| Pattern | What it matches |
|---------|-----------------|
| `>\s*$` | Claude Code standard input prompt |
| `❯\s*$` | Unicode prompt (oh-my-zsh, starship, etc.) |
| `\$\s*$` | Shell prompt |
| `\(y/n\)\s*$` | Lowercase yes/no confirmation |
| `\[Y/n\]\s*$` | Mixed-case yes/no with default |
| `Do you want to` | Prose confirmation prompt |
| `Allow .+\?` | Claude Code tool approval prompt |
| `Press Enter` | Continue/pause prompt |

Matching is case-insensitive for prose patterns (`Do you want to`,
`Allow .+?`, `Press Enter`).

---

## Ring Buffer Specification

- Capacity: 4096 bytes (fixed)
- When full, oldest bytes are overwritten (circular)
- On prompt evaluation, the trailing bytes (up to 512 bytes from the end of
  the buffer, or full buffer if less) are extracted, ANSI-stripped, and
  matched against the prompt patterns
- The buffer is allocated once at session start; no resizing
