# Requirements: VM Lifecycle Recovery

> **Status: Stub — order 2.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

The VM smoke test verifies successful startup and the core path. Day-to-day operation additionally requires reliable state transitions and failure handling: start, stop, restart, crashes, sleep/wake, and the guest clock.

## Goal

The Docker VM behaves predictably during repeated and interrupted lifecycle operations, without duplicate VMs, stale locks, or unnoticed state loss.

## Preliminary Scope

- Well-defined states and permitted transitions for start, stop, and restart.
- Idempotent or clearly rejected behavior for duplicate or concurrent commands.
- Recovery after app crashes, VM crashes, stale PID/lock files, and orphaned sockets.
- Controlled shutdown with a timeout and traceable forced shutdown.
- Mac sleep/wake, including clock synchronization and restoration of Docker readiness.
- Consistency between VM state, Docker socket, context, and UI.
- Diagnostics for state transitions without sensitive data.

## Out of Scope

- The reproducible happy-path setup belongs to `vm-smoke-test-harness`.
- Data migrations and rollback of disk metadata belong to `data-safety-and-upgrades`.
- Compose, network, and bind mount behavior will get their own specs.

## Open Questions

- Which states are publicly visible to the UI and automation?
- When may a restart happen automatically, and when is a user decision required?
- How can an intentionally induced crash be tested reproducibly?
- Which sleep/wake cases can be automated reliably on a self-hosted runner?

## Next Step

Analyze the existing `VMController`, supervisor, lock, clock sync, and app termination paths, then derive requirements with failure-injection scenarios.