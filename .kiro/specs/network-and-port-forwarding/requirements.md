# Requirements: Network and Port Forwarding

> **Status: Stub — order 6.** This stub captures the goal and scope. Measurable acceptance criteria plus `design.md` and `tasks.md` will be added before implementation.

## Context

Published container ports must be reachable on the Mac without unnecessarily changing the user's network environment. VPNs, occupied ports, different IP families, and DNS can significantly affect this behavior.

## Goal

TCP/UDP forwarding, address binding, port conflicts, and name resolution have documented, tested behavior, including understandable failure cases.

## Preliminary Scope

- TCP and UDP port forwarding for published container ports.
- IPv4 and IPv6 expectations for `localhost`, explicit loopback addresses, and wildcard bindings.
- Occupied host ports, privileged-looking ports, and conflicts with other applications.
- Dynamic updates on container start, stop, and VM restart.
- Behavior with VPNs, changing networks, and sleep/wake.
- DNS resolution from containers and access to host services where supported.
- Cleanup of orphaned listeners and actionable diagnostics for bind failures.

## Out of Scope

- The simple TCP loopback verification belongs to `vm-smoke-test-harness`.
- Full network compatibility with Docker Desktop or all VPN products is not a goal of this stub.
- Pure VM state transitions belong to `vm-lifecycle-recovery`.

## Open Questions

- Which IPv6 semantics should actually be supported, and which mapping is intended?
- Which VPN configurations are reproducibly testable?
- How are port conflicts reported in the UI and logs?
- Which host name resolution is officially supported?

## Next Step

Analyze the existing `PortForwarder`, Docker API, and guest networking paths and create a matrix of protocol, address, port state, and network environment.