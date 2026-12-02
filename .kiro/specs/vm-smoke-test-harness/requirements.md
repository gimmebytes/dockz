# Requirements: VM Smoke Test Harness

## Context

DockZ already has unit tests for pure business logic and a CI workflow that builds the app. The core functionality—starting a real Linux VM with `dockerd` and running containers through it—is not currently covered by automated tests.

This spec creates a reproducible, isolated smoke test for exactly that core path. It is a prerequisite for making later hardening changes safely and in small PRs.

## Goal

A developer can use a documented command to start a release build of DockZ, boot an isolated Docker VM, verify a small number of critical Docker workflows, and completely clean up the environment afterwards.

## Non-Goals

- No replacement for the full Docker compatibility matrix.
- No tests for sleep/wake, upgrades, Kubernetes, or Linux machines; these will get their own specs.
- No signing, notarization, or publishing of artifacts.
- No performance benchmarks.
- No change to DockZ's production behavior unless strictly required for test isolation.

## Requirements

### R1: Reproducible Entry Point

**User Story:** As a maintainer, I want to run the smoke test with a documented command so that I can use it identically locally and in CI.

Acceptance Criteria:

- The entry point checks before starting that macOS 15 or later and Apple Silicon are available.
- The entry point checks for required tools and reports missing prerequisites clearly.
- The test can use an existing release build or create one through the documented build process.
- The overall run exits with code 0 on success and a non-zero exit code on failure.
- Every verification step has an explicit timeout; a hanging step terminates the run with a clear error message.

### R2: Complete Isolation

**User Story:** As a developer, I want to run the smoke test without changing my own DockZ installation, Docker configuration, or running containers.

Acceptance Criteria:

- The test uses a newly created temporary data directory and the existing mechanism for selecting the DockZ storage root.
- The test's Docker CLI context and Docker configuration reside in a dedicated temporary `DOCKER_CONFIG`.
- The test does not read from or write to the default `~/.dockz` directory.
- The test changes neither the user's current Docker context nor any of their existing Docker contexts.
- An already running DockZ instance is neither terminated nor reused; in this case, the test aborts in a controlled manner or uses a demonstrably separate instance.
- The test deletes only resources that it created itself.

### R3: VM and Docker Core Path

**User Story:** As a maintainer, I want to verify the actually shipped VM and Docker path so that a successful test provides more assurance than the unit tests.

Acceptance Criteria:

- The test starts the built DockZ app and waits until the VM and Docker socket are operational.
- The test successfully runs at least `docker version` and `docker info` through the isolated Docker context.
- The test starts a container from a versioned image that is not referenced as `latest` and verifies its output and exit code.
- The test verifies a bind mount with a temporary file in both directions.
- The test publishes a container's TCP port and verifies that it is reachable through the documented loopback address.
- The test stops and removes the containers, networks, and volumes it created.

### R4: Reliable Cleanup and Diagnostics

**User Story:** As a maintainer, I want enough information to investigate a failure without test residue affecting the next run.

Acceptance Criteria:

- Cleanup runs on failures and manual interruption as far as the operating system permits.
- A successful run leaves no test VM, containers, volumes, contexts, or temporary data behind.
- A failed run preserves the relevant logs and the name of the failed step.
- The output identifies at least the current step, its result, and the location of diagnostic information.
- Credentials, tokens, and contents from the Docker configuration are not included in logs.

### R5: Repeatability and CI Suitability

**User Story:** As a reviewer, I want to use the smoke test as a reliable quality gate so that later changes do not silently break the Docker core path.

Acceptance Criteria:

- Two consecutive runs on the same machine are independent of each other and produce the same result.
- The test is documented for a self-hosted macOS 15 ARM64 runner; a GitHub-hosted runner is used only if the required Virtualization.framework functionality is demonstrably available there.
- The existing CI for builds and unit tests remains operational without changes.
- The documentation describes prerequisites, invocation, timeouts, log locations, and known limitations.
- A smoke test failure is distinguishable from a test environment failure.

## Acceptance Criteria for the Entire Spec

- The smoke test runs successfully twice in a row on a supported Mac.
- The DockZ default data directory and the user's active Docker context are unchanged before and after the run.
- An intentionally induced failure in a verification step produces a non-zero exit code and preserves the associated logs.
- The test scope and the checks intentionally omitted are documented.