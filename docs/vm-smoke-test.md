# VM Smoke Test

The VM smoke test boots the real, signed DockZ app with a disposable data root and verifies the Docker core path end to end. It is intentionally separate from `DockzApp test`: the in-process unit tests cannot exercise Virtualization.framework, the app lifecycle, a real `dockerd`, or Docker CLI context isolation.

## What it covers

A standard run:

1. Builds or verifies the signed `DockZ.app` bundle and its virtualization entitlement.
2. Creates a fresh VM image in a temporary data root.
3. Starts the app and waits for the Docker socket, the `dockz` context, and a successful Docker API call.
4. Runs `docker version` and `docker info` through the isolated context.
5. Pulls a versioned `linux/arm64` image and records its digest.
6. Checks container output and exit code 0, plus an expected exit code of 42.
7. Checks a bind mount in both directions.
8. Creates a network and volume, then reads a file written through that volume from a second container.
9. Publishes a container port on `127.0.0.1` and verifies HTTP access through DockZ's port forwarding.
10. Removes all test resources and verifies that the user's DockZ data and Docker context are unchanged.

It does not cover sleep/wake, upgrades, Kubernetes, Linux machines, performance, or the production graceful-shutdown path. Those are tracked by separate specs.

## Prerequisites

- Apple Silicon Mac with macOS 15 or later.
- A logged-in GUI session. `NSApplication` and Virtualization.framework are not reliably available from a plain SSH session.
- At least 10 GiB of free disk space on the system, home, and repository volumes.
- Network access to:
  - `dl-cdn.alpinelinux.org` for the Alpine netboot image,
  - `github.com` for build dependencies and, if needed, the managed Docker CLI,
  - `download.docker.com` if no system Docker CLI is installed,
  - Docker Hub (`registry-1.docker.io` and `auth.docker.io`) when the test image comes from Docker Hub.
- No running DockZ instance. The harness refuses to terminate or reuse an existing one.
- `curl`, `nc`, `mktemp`, `shasum`, `codesign`, `plutil`, `find`, `stat`, `pgrep`, `awk`, and `sed`.
- When a build is needed: Swift/Command Line Tools, `git`, `security`, `iconutil`, `strip`, and `/usr/libexec/PlistBuddy`.

A system Docker CLI is optional. If none exists at the standard locations, the harness installs DockZ's pinned managed CLI into the temporary data root. It does not install shell integration.

## Quick start

From the repository root on a supported Mac:

```bash
make smoke-test
```

This rebuilds `build/DockZ.app` and runs the harness. To reuse the current build (or build only if it is missing):

```bash
make smoke-test-existing
```

Direct invocation is equivalent:

```bash
scripts/vm-smoke-test.sh                 # use or create build/DockZ.app
scripts/vm-smoke-test.sh --build         # force a rebuild
scripts/vm-smoke-test.sh --app /path/to/DockZ.app
scripts/vm-smoke-test.sh --keep-logs     # retain verbose logs on success
scripts/vm-smoke-test.sh --keep-data     # keep the temporary VM and bind data
```

A successful run ends with `DOCKZ_SMOKE_OK` and exit code 0. A failure ends with `DOCKZ_SMOKE_FAILED`, a step name, a failure class, and the artifact path.

## Isolation guarantees

The harness is designed to leave the developer's environment alone:

- A short temporary work root (`/tmp/dz-smoke.XXXXXX`) holds the VM data and the test's `DOCKER_CONFIG`.
- The data root is created before any app or CLI invocation. This avoids `StorageLocation` falling back to `~/.dockz` when the requested path does not exist.
- The bind-mount directory is created under `$HOME`, because the guest sees the host home directory at the same absolute path. `/tmp` is not a valid substitute for this check.
- `DOCKER_HOST`, `DOCKER_CONTEXT`, `DOCKER_TLS_VERIFY`, `DOCKER_CERT_PATH`, `DOCKER_API_VERSION`, `DOCKER_DEFAULT_PLATFORM`, and `DOCKER_CLIENT_TIMEOUT` are cleared for test processes.
- All Docker commands use the temporary `DOCKER_CONFIG` and `--context dockz`. The user's current context is never switched.
- An already running DockZ instance causes a controlled abort.
- Only resources carrying the unique run label `com.dockz.smoke.run=<run-id>` are removed.
- Before and after the run, the harness compares metadata for `~/.dockz`, the user's Docker config, and Docker context metadata. It does not copy file contents.

`--keep-data` is a debug escape hatch. It intentionally leaves the temporary VM and bind directory in place and prints their paths.

## Exit codes

| Code | Meaning |
|---:|---|
| 0 | All checks and cleanup passed |
| 1 | Product or assertion failure, including an injected failure |
| 2 | Environment or prerequisite failure |
| 3 | Release build, VM image build, or managed CLI installation failure |
| 124 | A named step exceeded its timeout |
| 130 / 143 | Manual interrupt or termination |

The final machine-readable line has this form:

```text
DOCKZ_SMOKE_FAILED step=port-forward kind=timeout logs=build/smoke-artifacts/<run-id>
```

## Timeouts

Every step has its own timeout. The defaults can be overridden with environment variables:

| Variable | Default (seconds) | Step |
|---|---:|---|
| `DOCKZ_SMOKE_BUILD_TIMEOUT` | 900 | Release build and managed CLI installation |
| `DOCKZ_SMOKE_IMAGE_BUILD_TIMEOUT` | 2400 | VM image build |
| `DOCKZ_SMOKE_VM_TIMEOUT` | 300 | VM socket appearance |
| `DOCKZ_SMOKE_DOCKER_TIMEOUT` | 180 | Docker socket, context, and API readiness |
| `DOCKZ_SMOKE_COMMAND_TIMEOUT` | 30 | `docker version` and `docker info` |
| `DOCKZ_SMOKE_PULL_TIMEOUT` | 600 | Image pull and platform inspection |
| `DOCKZ_SMOKE_CHECK_TIMEOUT` | 120 | Container, bind mount, network, and volume checks |
| `DOCKZ_SMOKE_PORT_TIMEOUT` | 120 | Loopback port forwarding check |
| `DOCKZ_SMOKE_CLEANUP_TIMEOUT` | 60 | Docker resource cleanup and app shutdown |

`DOCKZ_SMOKE_VM_TIMEOUT` bounds the VM socket phase; `DOCKZ_SMOKE_DOCKER_TIMEOUT` bounds the subsequent Docker context and API readiness phase.
## Image and port overrides

`DOCKZ_SMOKE_IMAGE` defaults to `nginx:1.27.5-alpine`. The harness pulls it for `linux/arm64`, verifies the image platform, and records the resolved digest in `image-digest.txt`. An override must include an explicit tag or a full `sha256` digest; `latest` is rejected.

`DOCKZ_SMOKE_PORT` can pin the loopback host port. It must be in the range 1024–65535 and free. Without an override, the harness chooses a free port in the 20000–39999 range.

## Failure injection and cleanup verification

Set `DOCKZ_SMOKE_FAIL_AT` to a valid step name to make that step fail after its real work has completed. This verifies the failure path without breaking the product code. Valid steps are:

```text
redaction-selftest platform-tools network-preflight release-build verify-app
install-docker-cli capture-user-state host-port create-vm-image start-app
verify-isolation vm-ready docker-ready docker-version docker-info pull-image
container-output container-exit-code bind-mount network-volume port-forward
```

The convenience target uses `port-forward`:

```bash
make smoke-test-failure
```

Expected result:

- Exit code 1 with `kind=injected`.
- `FAILED_STEP` contains `port-forward`.
- Diagnostic logs are retained.
- The test VM, containers, network, volume, context, and temporary directories are still removed.

## Artifacts and redaction

Artifacts are written below `build/smoke-artifacts/<run-id>/` (ignored by Git):

- `summary.log` — step results and durations,
- `FAILED_STEP` and `STEP_TIMEOUT` on failures,
- `steps/` — one log per step,
- `app-stdout.log` and `app-stderr.log`,
- `diagnostics/` — copies of `host.log`, `console*.log`, and `builder/build.log`,
- `image-digest.txt` and `port-response.html`,
- `isolation.log` and, on failure, `isolation.diff`.

On success, verbose step and app logs are removed unless `--keep-logs` is set. On failure, diagnostics are retained and the path is printed.

The harness never copies the Docker config, certificates, or registry credentials into artifacts. It does not run `docker context inspect` into logs. Text artifacts are additionally redacted for common `auth`, `password`, `token`, `secret`, authorization-header, bearer-token, and URL-userinfo patterns. A canary self-test verifies the redaction before the VM starts.

## GitHub Actions

The workflow `.github/workflows/vm-smoke.yml` is manual (`workflow_dispatch`) and targets a self-hosted runner with these labels:

```text
self-hosted, macOS, ARM64, macos-15, dockz-vm
```

Use a physical Apple Silicon Mac with a logged-in GUI session. Add the custom labels `macos-15` and `dockz-vm` when registering the runner, or adjust the workflow to match your runner labels.

Standard GitHub-hosted `macos-15` runners are not currently suitable: GitHub documents that nested virtualization is not supported on its ARM64 macOS runners because of an Apple Virtualization.framework limitation ([GitHub-hosted runners reference](https://docs.github.com/actions/reference/runners/github-hosted-runners#limitations-for-arm64-macos-runners)). The existing build and unit-test CI therefore remains on GitHub-hosted runners, while this workflow is the quality gate for the real VM path.

The workflow has no `pull_request` trigger, so untrusted fork code is not executed automatically on the privileged runner. Failure artifacts are uploaded with seven-day retention.

## Troubleshooting

- **`step=platform-tools`**: Confirm macOS 15+, Apple Silicon, the required tools, and at least 10 GiB free space.
- **`a DockZ instance is already running`**: Quit the existing app; the harness will not kill it.
- **`step=network-preflight`**: Check VPN, proxy, DNS, and access to the listed download sources.
- **`step=release-build`**: Run `scripts/build-and-bundle-app.sh` directly and inspect its output.
- **`step=create-vm-image`**: Inspect `diagnostics/build.log` and `diagnostics/console.log`.
- **`step=docker-ready`**: Inspect `diagnostics/host.log`, `diagnostics/console.log`, and the app stderr log.
- **`step=bind-mount`**: Ensure the test directory is under `$HOME`; the harness creates it there automatically.
- **`step=port-forward`**: Check for a local port conflict or set `DOCKZ_SMOKE_PORT` to a known free port.
- **Cleanup failure**: Inspect `isolation.diff`, `steps/cleanup-docker.log`, and `steps/stop-app.log` in the artifact directory.

## Local acceptance checklist

On a supported Mac, run:

```bash
bash -n scripts/vm-smoke-test.sh
make test
make smoke-test
make smoke-test
make smoke-test-failure
```

If `shellcheck` is installed, also run `shellcheck scripts/vm-smoke-test.sh`.

Then confirm:

- Both standard runs pass independently.
- `~/.dockz` and the active Docker context are unchanged.
- No `/tmp/dz-smoke.*` or `~/.dockz-smoke-bind.*` directories remain after standard runs.
- The injected failure exits non-zero, retains logs, and still removes all test resources.