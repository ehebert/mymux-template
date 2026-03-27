<!--
SYNC IMPACT REPORT
==================
Version change: [uninitialized template] → 1.0.0 (initial ratification)

Principles added:
  I.   Testability-First (NON-NEGOTIABLE)
  II.  Observability by Design (NON-NEGOTIABLE)
  III. Native Platform Idioms
  IV.  Session Resilience
  V.   Simplicity & YAGNI

Sections added:
  - Quality Gates
  - Development Workflow
  - Governance

Templates requiring updates:
  ✅ .specify/templates/plan-template.md
     — Constitution Check gate references Principles I & II explicitly.
       The existing "Gates determined based on constitution file" placeholder
       will resolve correctly once the plan command reads this file.
  ✅ .specify/templates/spec-template.md
     — "Independent Test" and mandatory observability acceptance criteria
       align with Principles I & II. No structural change required.
  ✅ .specify/templates/tasks-template.md
     — Phase 2 Foundational tasks already include logging/error-handling
       setup; Principle II mandates structured event emission there.
       No structural change required.
  ⚠ .specify/templates/constitution-template.md
     — Template itself is not updated (working on memory copy only,
       per skill instructions). No action needed.

Deferred items:
  None — all placeholders resolved.
-->

# mymux Constitution

## Core Principles

### I. Testability-First (NON-NEGOTIABLE)

Every feature MUST be defined by its acceptance tests before any
implementation begins. The Red-Green-Refactor cycle is mandatory:

- Tests MUST be written and confirmed failing before implementation starts.
- Each user story MUST be independently testable as a standalone MVP —
  implementing only that story must yield a demonstrable, verifiable result.
- Unit tests target isolated components (models, services, state machines).
- Integration tests verify inter-component contracts (persistence ↔ UI,
  MCP tool ↔ session state).
- No task phase may be marked complete until its acceptance criteria pass.

**Rationale**: macOS AppKit code is notoriously hard to retrofit with tests.
Defining test boundaries upfront is the only reliable way to keep the codebase
changeable as session-management complexity grows.

### II. Observability by Design (NON-NEGOTIABLE)

Every meaningful state transition, session lifecycle event, and error
condition MUST emit a structured, queryable signal. Specifically:

- Session state changes (active → thinking → waiting → suspended) MUST be
  logged with a timestamp, session ID, and track ID.
- Errors at system boundaries (PTY spawn failure, persistence write failure,
  MCP socket error) MUST be logged at ERROR level with full context; they
  MUST NOT be silently swallowed.
- OS-level notifications MUST only fire when the underlying event has been
  durably logged first — no fire-and-forget notifications.
- Structured logging format: key=value pairs or JSON; free-form strings are
  prohibited for machine-readable fields.
- The app's own state MUST be inspectable via MCP tools so Claude Code agents
  can observe and react to session status programmatically.

**Rationale**: The core value proposition of mymux is real-time visibility
into many concurrent sessions. If the app cannot observe itself reliably, it
cannot surface that visibility to users or agents.

### III. Native Platform Idioms

Swift/AppKit patterns MUST be followed; platform delegation is preferred over
re-implementation:

- SwiftTerm handles all PTY lifecycle, escape sequence parsing, input
  encoding, scrollback, and text selection. The app layer MUST NOT
  re-implement any of these.
- AppKit data-flow patterns (target-action, delegate, Combine/NotificationCenter
  where appropriate) MUST be used for UI ↔ model communication.
- No third-party UI frameworks may be introduced without an architectural
  decision record.
- Memory management MUST follow ARC conventions; retain cycles in terminal
  views and delegates are treated as P1 bugs.

**Rationale**: The workshop context and solo-developer target require the
codebase to remain legible to any Swift developer. Bespoke abstractions over
platform APIs erode that legibility.

### IV. Session Resilience

Work track and console state MUST survive app and machine restarts:

- All user-created state (tracks, consoles, metadata, context notes) MUST be
  persisted to disk before the operation is considered complete.
- The persistence layer MUST be the source of truth; in-memory state is a
  cache, not authoritative.
- On launch, the app MUST restore all persisted tracks and consoles and
  attempt to re-establish terminal sessions automatically.
- Persistence failures MUST surface to the user — silent data loss is
  prohibited.

**Rationale**: Session continuity is one of the three core problems mymux
solves. Violating this principle removes a foundational product promise.

### V. Simplicity & YAGNI

Complexity MUST be justified by a current, documented requirement:

- No abstraction layer, pattern, or helper MUST be introduced unless at least
  two concrete use cases exist in the current feature scope.
- Speculative generalization is prohibited; if a requirement does not exist
  in spec.md it MUST NOT drive implementation.
- Complexity violations (e.g., extra architectural layers, additional
  dependencies) MUST be recorded in the plan's Complexity Tracking table with
  rationale and rejected simpler alternatives.

**Rationale**: mymux is a personal developer tool. Accidental complexity is
the primary risk to long-term maintainability and workshop reproducibility.

## Quality Gates

Every feature plan MUST pass these gates before Phase 0 research and MUST be
re-checked after Phase 1 design:

- **Gate Q1 (Testability)**: Each user story has at least one acceptance
  scenario that can be executed without manual observation of UI state.
- **Gate Q2 (Observability)**: Every new state-changing operation lists the
  log events and/or notifications it will emit.
- **Gate Q3 (Persistence)**: Any new entity or state is accounted for in the
  persistence strategy; in-memory-only is explicitly justified if chosen.
- **Gate Q4 (Simplicity)**: No new third-party dependency is added without
  entry in the Complexity Tracking table.

Violations that are accepted MUST be recorded in the plan's Complexity
Tracking table before implementation begins.

## Development Workflow

- Feature branches use sequential numbering: `###-feature-name`
  (e.g., `001-work-tracks`, `002-session-persistence`).
- The Constitution Check in plan.md MUST be completed and gate results
  recorded (pass/violation+justification) before any implementation task
  begins.
- Each task phase ends with a checkpoint: the user story must be demonstrably
  functional and its tests must pass before the next phase starts.
- Commits after each task or logical group; commit messages reference the
  task ID (e.g., `T012: implement WorkTrack model`).
- PRs must include structured log output confirming new observability signals
  fire correctly (manual verification or automated test output acceptable).

## Governance

This Constitution supersedes all other practices, guidelines, and informal
conventions for the mymux project. Conflicts are resolved in favor of this
document.

**Amendment procedure**:
1. Identify the principle or section requiring change.
2. Determine version bump type (MAJOR / MINOR / PATCH) per semantic
   versioning rules described in the speckit.constitution skill.
3. Update this file, increment the version, set Last Amended to today.
4. Run the consistency propagation checklist across all templates and command
   files; record results in the Sync Impact Report.
5. Commit with message: `docs: amend constitution to vX.Y.Z (<summary>)`

**Compliance review**: All PRs and plan reviews MUST verify Constitution
Check gates. Failing gates block merge unless a justified exception is
recorded in the Complexity Tracking table.

**Versioning policy**: Version follows semantic versioning.
- MAJOR: removal or backward-incompatible redefinition of a principle.
- MINOR: new principle or section added.
- PATCH: clarifications, wording, typo fixes.

**Version**: 1.0.0 | **Ratified**: 2026-03-27 | **Last Amended**: 2026-03-27
