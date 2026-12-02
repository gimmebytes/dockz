# Requirements: Compose & Buildx E2E

> **Status: Stub — order 4.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

In addition to individual containers, Docker Compose and image builds are core workflows. They combine networks, volumes, bind mounts, environment variables, build contexts, and port forwarding, so they can reveal failures that the simple smoke test does not cover.

## Goal

The most important Compose and build workflows are automatically tested against the real DockZ VM and provide actionable diagnostics on failure.

## Preliminary Scope

- Verify the availability and version of the managed Compose CLI.
- `docker compose up`, status, logs, `down`, and restart using a small multi-service project.
- Service-to-service communication, published ports, volumes, and bind mounts.
- Environment variables and `.env` files without logging their values.
- `docker build` with a small, versioned build context and a reproducible result.
- Buildx availability, builder selection, and `docker buildx build` for the supported target platform.
- Build cache behavior and cleanup of test-owned resources only.
- Clear distinction between product failures, registry/network failures, and missing CLI plugins.

## Out of Scope

- The individual container, bind, and port happy path belongs to `vm-smoke-test-harness`.
- Deep bind mount semantics belong to `bind-mount-semantics`.
- Full Docker compatibility and unsupported Buildx drivers are not goals of this stub.

## Open Questions

- Which Compose and Buildx versions are supported or shipped?
- Which Buildx drivers work with the DockZ VM, and which one is the default?
- Which registry may be used for reproducible tests?
- Which parts run locally and which run on the self-hosted VM runner?

## Next Step

Review the existing Compose plugin installation and Docker CLI resolution, define a minimal set of Compose/build fixtures, and determine how the smoke harness foundation will be reused.