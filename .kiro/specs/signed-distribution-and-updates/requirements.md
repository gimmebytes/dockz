# Requirements: Signed Distribution and Updates

> **Status: Stub — later.** This spec will deliberately be elaborated after the operational and test specs. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

For reliable distribution beyond local development builds, app signing, hardened runtime, notarization, and update integrity must work together. Failures in this area can block installation or updates for all users.

## Goal

Release artifacts are reproducibly signed with Developer ID, notarized, and protected against tampering during updates; the release process remains reproducible and auditable.

## Preliminary Scope

- Developer ID signing for the app and embedded executable components.
- Hardened runtime and minimal, documented entitlements.
- Notarization, stapling, and verification of the final DMG/app artifact.
- Separation of release, signing, and publishing steps.
- Integrity verification and a trust model for updates.
- Behavior on failed download, invalid signature, and interrupted update.
- Rollback or recovery strategy for faulty releases.
- Documentation for certificate rotation and loss of signing credentials.
- Interaction with the Homebrew cask without affecting local development builds.

## Out of Scope

- This spec does not change the current development and ad-hoc signing path until it is elaborated.
- Data migrations belong to `data-safety-and-upgrades`.
- Smoke and E2E test infrastructure belongs to the respective test specs.

## Open Questions

- Which update mechanism is supported long term?
- Which artifacts must be signed or verified individually?
- How are notarization failures and Apple service outages handled?
- Which release evidence is retained permanently?

## Next Step

Review the existing release workflow, build script, entitlements, and cask process, then specify a signed, verifiable release chain with failure and recovery cases.