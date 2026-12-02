# Requirements: Bind Mount Semantics

> **Status: Stub — order 5.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

Developers expect source code from the macOS home directory to be reliably readable and writable inside the container. Editors and build tools use different write patterns, including direct writes, truncation, and atomic saves through temporary files plus rename.

## Goal

The supported bind mount semantics are documented and reliable for the most important editor, file event, and hot reload workflows.

## Preliminary Scope

- Atomic editor saves through a temporary file and rename.
- Direct writes, truncation, append, and replacement of existing files.
- File events in both directions and their timing behavior.
- Ownership, groups, modes, and the behavior of `chmod`/`chown`.
- New, deleted, renamed, and nested files.
- Symlinks and their resolution inside and outside the share.
- Hot reload of a sample workflow with documented limitations.
- Concurrent access and conflict behavior where reproducibly testable.

## Out of Scope

- The simple bidirectional bind mount verification belongs to `vm-smoke-test-harness`.
- Full macOS filesystem emulation is not a goal of this stub.
- Network and port questions belong to `network-and-port-forwarding`.

## Open Questions

- Which editors and hot reload tools define the supported reference cases?
- What ownership mapping is expected between the macOS user and the Linux container?
- Which event latencies and event losses are acceptable?
- Which cases are fundamentally impossible with the current share technology?

## Next Step

Analyze the current home share, fstab, and guest setup paths, create reproducible filesystem fixtures, and separate supported semantics from intentionally unsupported ones.