# Requirements: Diagnostics and Supportability

> **Status: Stub — order 7.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

VM, Docker, and network failures are difficult to support without useful diagnostics. At the same time, logs and support exports may contain paths, tokens, registry data, or other private information.

## Goal

DockZ provides bounded, understandable diagnostic data and generates a redactable support export whose contents the user can review before sharing.

## Preliminary Scope

- Rotating, size-limited host, console, builder, and test logs.
- Consistent retention across app restarts and VM boots.
- Understandable errors with step, cause, next useful action, and log reference.
- Support export with a manifest of included files and redacted contents.
- Redaction for tokens, passwords, authorization headers, URL userinfo, and known secret fields.
- Preview or documented review before sharing.
- No automatic transmission of diagnostic data.
- Diagnostics for failed smoke and E2E runs.

## Out of Scope

- Domain-specific recovery measures belong to the respective lifecycle, data, and network specs.
- Automatic telemetry or an upload service is not a goal of this stub.
- Notarization and distribution belong to `signed-distribution-and-updates`.

## Open Questions

- Which logs and metadata are actually needed for the most common support cases?
- Which retention limits are sensible?
- How is redaction tested without placing real secrets in fixtures?
- Which export format is easiest for users and maintainers to review?

## Next Step

Inventory existing log sources, rotation mechanisms, and error presentation; then design a privacy-friendly support bundle and a redaction test strategy.