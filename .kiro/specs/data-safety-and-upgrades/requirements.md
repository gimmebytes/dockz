# Requirements: Data Safety and Upgrades

> **Status: Stub — order 3.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

DockZ manages persistent user data through `disk.img`, EFI data, machine identifiers, and configuration files. Changes to this format or to upgrade paths must not silently damage existing containers, images, and volumes.

## Goal

Data formats and upgrades are versioned, verifiable, and atomic where possible. Failures lead to a well-defined state with a documented recovery or rollback option.

## Preliminary Scope

- Versioned metadata for the disk and data layout.
- Compatibility checks before starting a migration.
- Atomic or interruption-safe migrations with before/after validation.
- Rollback on failed migration without destroying the original prematurely.
- Behavior on a full disk, write errors, and interrupted upgrades.
- Upgrade paths from supported released versions to the current version.
- Clear user and log messages without sensitive content.
- Backup and recovery recommendations for cases that cannot be repaired automatically.

## Out of Scope

- Pure VM process recovery belongs to `vm-lifecycle-recovery`.
- Signing, notarization, and secure distribution of app updates belong to `signed-distribution-and-updates`.
- Diagnostic export and general log rotation belong to `diagnostics-and-supportability`.

## Open Questions

- Which released versions must be supported as upgrade sources?
- Which metadata is versioned alongside `disk.img`?
- How much additional space may a migration temporarily require?
- Which failures allow automatic rollback, and which require manual recovery?

## Next Step

Document the current data layout, existing settings/disk write paths, and release history; then derive a versioned state model and testable upgrade fixtures.