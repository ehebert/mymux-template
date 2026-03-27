# Feature Specification: mymux — Multi-Session Claude Code Orchestrator

**Feature Branch**: `001-mymux-core-app`
**Created**: 2026-03-27
**Status**: Draft
**Input**: Founding documents in `./founding-docs/`

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Real-Time Session Status at a Glance (Priority: P1)

A developer has 5 Claude Code sessions running simultaneously across two
projects. Without leaving the app or switching terminal tabs, they can see
exactly which sessions are actively producing output, which are silently
thinking, which are blocked waiting for their input, and which have stopped.

**Why this priority**: This is the core problem mymux solves. If a developer
cannot see session status at a glance, the entire value proposition collapses.
Every other feature depends on the developer being able to trust the status
indicators.

**Independent Test**: Launch 3+ sessions; observe that the sidebar correctly
reflects each session's state (active, thinking, waiting, suspended) within
one second of a state change. Verify state changes without interacting with
any individual session window. Confirm a macOS notification fires when any
session enters the waiting state.

**Acceptance Scenarios**:

1. **Given** multiple sessions are running, **When** a session produces
   output, **Then** the sidebar shows a green active indicator for that session
   within 1 second.

2. **Given** a session has gone silent, **When** no output has appeared for
   approximately 1 second, **Then** the sidebar transitions that session to a
   "thinking" indicator visually distinct from active.

3. **Given** a session is silent and displaying an input prompt, **When** the
   app detects the prompt pattern, **Then** the sidebar shows an amber
   "waiting" indicator with an attention badge, and a macOS notification fires
   so the developer is alerted even if the app is not in the foreground.

4. **Given** a session's process has exited, **When** the app detects
   termination, **Then** the sidebar shows a gray "suspended" indicator.

5. **Given** multiple sessions in a track are in the "waiting" state,
   **When** the track is collapsed in the sidebar, **Then** the track header
   shows a count badge of how many sessions are waiting — visible without
   expanding the track.

---

### User Story 2 - Organize Sessions into Work Tracks (Priority: P2)

A developer working on three features across two repositories creates separate
named work tracks for each feature and adds multiple Claude Code sessions
(consoles) to each track. They can rename, reorganize, and remove sessions and
tracks without losing their work.

**Why this priority**: Organization is the mechanism that makes status
monitoring useful at scale. Without grouping, a flat list of 10 sessions
becomes unmanageable. Work tracks are the foundational structure all other
features build on.

**Independent Test**: Create two tracks with different names and repository
paths. Add two consoles to each. Drag a console from one track to the other.
Delete one track and verify its consoles are also removed. Confirm the
remaining track and its consoles are correctly shown.

**Acceptance Scenarios**:

1. **Given** the app is open, **When** the developer clicks "New Track" and
   provides a name (with optional repository path, branch, and context notes),
   **Then** the new track appears in the sidebar as a collapsible section.

2. **Given** a track exists, **When** the developer clicks the add-console
   button within that track, **Then** a new Claude Code session starts inside
   that track's configured repository path and appears as a child row.

3. **Given** sessions exist in multiple tracks, **When** the developer drags a
   session row from one track to another, **Then** the session moves and is
   shown under the new track.

4. **Given** a track is deleted via context menu with confirmation, **When**
   deletion is confirmed, **Then** the track and all its sessions are removed.

5. **Given** a session row is right-clicked, **When** "Delete Console" is
   selected, **Then** that session is terminated and removed from the sidebar.

---

### User Story 3 - Session Persistence Across Restarts (Priority: P3)

A developer quits the app or their machine restarts. When they reopen mymux,
all their tracks and sessions are still visible. They can restart any
previously-running session and Claude Code resumes from where it left off,
including conversation history.

**Why this priority**: Session continuity is one of the three core problems
mymux solves. Without persistence, every app restart destroys all
organizational work and conversation context.

**Independent Test**: Create two tracks with consoles and let them run. Quit
the app. Reopen it. Verify all tracks and consoles are shown as suspended.
Click Restart on one console and verify Claude Code resumes the prior
conversation (no re-prompting, prior context accessible).

**Acceptance Scenarios**:

1. **Given** tracks and sessions exist, **When** the app is quit, **Then** all
   live sessions are marked suspended and all metadata is saved — no
   organizational data is lost.

2. **Given** the app is reopened, **When** the sidebar loads, **Then** all
   previously-created tracks and sessions are visible in their prior order,
   shown with suspended state indicators.

3. **Given** a suspended session is selected, **When** the developer clicks
   "Restart," **Then** a new Claude Code session starts and resumes from the
   prior conversation checkpoint using the session's worktree name.

4. **Given** a restarted session connects, **When** it reports its working
   directory, **Then** activity logs and git status checks continue to work
   for that session without any manual reconfiguration.

---

### User Story 4 - Claude Reports Activity and Requests Input (Priority: P4)

A Claude Code session is running a long task. It records milestones in the
app's activity panel so the developer can monitor progress without reading
raw terminal output. When Claude needs a decision, it surfaces a native dialog.
When it completes a significant step, it sends a notification.

**Why this priority**: This transforms mymux from a passive monitor into a
two-way communication channel where Claude actively participates in
orchestration. Without this, developers must read terminal output to track
progress — defeating the purpose of the activity panel.

**Independent Test**: Run a Claude session that calls each MCP tool. Verify
activity log entries appear in the right panel in real time, a notification
fires on `notify_user`, a native dialog appears and blocks until responded to
on `request_user_input`, and the sidebar title updates on `set_terminal_title`.

**Acceptance Scenarios**:

1. **Given** a Claude session logs an activity message, **When** it is
   received, **Then** a timestamped entry appears immediately in the activity
   panel for that session.

2. **Given** the developer switches focus to a different session, **When**
   they look at the activity panel, **Then** it shows the log for the newly
   focused session.

3. **Given** Claude sends a notification with a message, **When** received,
   **Then** a macOS system notification fires and the session's sidebar row
   shows a badge.

4. **Given** Claude requests user input with a question and options, **When**
   the request arrives, **Then** a native dialog appears with those options as
   buttons; the dialog waits up to 5 minutes for a response before returning
   a timeout error to Claude.

5. **Given** Claude updates the terminal title, **When** the update is
   received, **Then** the session's display name in the sidebar reflects the
   new title.

---

### User Story 5 - Git Status and Shell Access Alongside Sessions (Priority: P5)

While a Claude Code session is running, the developer can see whether the
session's worktree has uncommitted changes and a line-diff summary directly
in the sidebar. They can also open a shell panel in the same directory to run
ad-hoc commands without interrupting Claude.

**Why this priority**: Developers frequently check git state and run commands
alongside Claude. Without this, they must switch to a separate terminal
application, breaking their workflow.

**Independent Test**: Open a session whose worktree has uncommitted changes.
Verify the sidebar row shows an amber name and a diff annotation. Open the
shell panel and verify it starts in the session's working directory. Close all
shell tabs and verify the panel collapses automatically.

**Acceptance Scenarios**:

1. **Given** a session has reported its working directory and the worktree has
   uncommitted changes, **When** the app polls git status, **Then** the
   session's sidebar row shows amber text with a diff summary (`+N -M`)
   within 10 seconds.

2. **Given** the developer clicks the shell panel toggle, **When** the panel
   opens, **Then** an interactive shell starts in the session's working
   directory (or the track's repo path if the working directory is unknown).

3. **Given** the shell panel is open with multiple tabs, **When** the
   developer closes the last tab, **Then** the panel collapses automatically.

4. **Given** the shell panel is hidden, **When** the developer re-opens it,
   **Then** the previously-running shell processes are still alive and in their
   prior state.

---

### Edge Cases

- What happens when a session's working directory path no longer exists on
  restart — does the app show a clear error or silently skip git checks?
- What if the `claude` CLI is not installed or not on PATH — is the failure
  surfaced clearly to the developer (not shown as a silent "suspended")?
- What if two sessions simultaneously call `request_user_input` — are both
  dialogs queued (one shown at a time) or does one block the IPC channel?
- What does Claude receive when the developer dismisses the input dialog
  without responding (e.g., closes the window)?
- How does git status polling behave for sessions in network-mounted
  directories with high latency — does it block the UI or is it isolated?

---

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The app MUST display all session states (active, thinking,
  waiting, suspended, completed) as distinct visual indicators in the sidebar,
  updating within 1 second of any state change.

- **FR-002**: The app MUST fire a macOS system notification and update the
  dock icon badge when any session transitions to the "waiting" state.

- **FR-003**: Users MUST be able to create named work tracks with optional
  repository path, branch, and context notes.

- **FR-004**: Users MUST be able to add Claude Code sessions to any track,
  with each session launching in that track's configured repository directory.

- **FR-005**: Users MUST be able to reorganize sessions across tracks via
  drag-and-drop, with a visual drop indicator during the drag.

- **FR-006**: Users MUST be able to delete tracks (and all their sessions
  with confirmation) and individual sessions via right-click context menus.

- **FR-007**: The app MUST persist all track and session metadata so that the
  sidebar state survives app quits, crashes, and machine reboots.

- **FR-008**: On app quit, all live sessions MUST be marked suspended; on
  relaunch, the sidebar MUST restore the full prior state automatically.

- **FR-009**: Users MUST be able to restart any suspended session, resuming
  Claude Code conversation history from the prior checkpoint via the session's
  named worktree.

- **FR-010**: Each Claude Code session MUST have access to exactly five MCP
  tools: `set_working_directory`, `log_activity`, `set_terminal_title`,
  `notify_user`, and `request_user_input`.

- **FR-011**: Activity log entries written via `log_activity` MUST appear in
  the app's activity panel in real time, scoped to the currently focused
  session.

- **FR-012**: `request_user_input` MUST present a native dialog and return the
  developer's selected response to Claude; if unanswered for 5 minutes, the
  tool MUST return a timeout error.

- **FR-013**: The app MUST display git dirty indicators (amber session name,
  diff summary `+N -M`, ahead-of-remote count `N↑`) for sessions with a
  known working directory, refreshed at most every 10 seconds.

- **FR-014**: Users MUST be able to open a shell panel below the focused
  session with support for multiple shell tabs, each running in the session's
  working directory.

- **FR-015**: Hiding the shell panel MUST NOT terminate the running shell
  processes; reopening the panel MUST restore them.

- **FR-016**: The system prompt delivered to each new Claude Code session MUST
  instruct Claude to call `set_working_directory` first, then use the other
  MCP tools for progress reporting and user communication.

### Key Entities

- **Work Track**: A named logical grouping with optional repository path,
  branch, and free-form context notes. Contains zero or more sessions.
  Persisted to disk.

- **Console (Session)**: A Claude Code terminal session belonging to one
  track. Has a display name, a derived worktree identifier, a persisted
  runtime status (live / suspended / completed), and a runtime-only working
  directory path. Persisted (working directory and display status are
  runtime-only).

- **Activity Log Entry**: A timestamped message produced by a Claude session
  via `log_activity`. Persisted, scoped to a session, displayed in the
  activity panel.

- **Session Display Status**: Derived at runtime from terminal output analysis
  (active / thinking / waiting). Not persisted; reconstructed on each session
  start.

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A developer can determine the status of all running sessions
  without interacting with any individual session; status reflects reality
  within 1 second of any state change.

- **SC-002**: A developer receives a macOS notification within 1 second of any
  session entering the "waiting" state, even when mymux is not the frontmost
  window.

- **SC-003**: After quitting and relaunching the app, 100% of previously
  created tracks and sessions are present in the sidebar with no manual
  reconstruction required.

- **SC-004**: A developer can restart a suspended session and have Claude Code
  resume its prior conversation without re-entering any context or prompts.

- **SC-005**: The app supports 10 or more simultaneous sessions without
  visible UI lag or missed status updates.

- **SC-006**: Activity log entries appear in the panel within 1 second of
  being written by Claude.

- **SC-007**: A developer's response to a native input dialog is delivered
  back to Claude within 1 second of submission; Claude receives a timeout
  error if no response is given within 5 minutes.

- **SC-008**: Git dirty status for all sessions with known working directories
  is refreshed within 10 seconds of a file change in that directory.

---

## Assumptions

- The developer's machine has `claude` CLI and Node.js 20+ installed; the app
  does not install or manage these runtime dependencies.
- Claude Code's own worktree mechanism maintains conversation history; the app
  provides the correct identifiers but does not manage conversation storage.
- Shell sessions in the shell panel are intentionally ephemeral — they are not
  persisted across app restarts and restart empty.
- The app is a single-user personal tool; no multi-user, sharing, or
  cloud-sync scenarios are in scope.
- Git indicators only appear for sessions where Claude has explicitly reported
  its working directory; the app does not fall back to the track's repo path
  for git checks.
- Multiple simultaneous `request_user_input` requests are queued and shown one
  at a time; requests do not block each other at the IPC layer.
