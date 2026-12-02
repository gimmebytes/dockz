# Design: VM Smoke Test Harness

## 1. Design Decision

The smoke test will be implemented as a standalone Bash harness in `scripts/vm-smoke-test.sh`. It starts the actual built and signed `build/DockZ.app`, creates a real Docker VM in a disposable data directory, and verifies it through the Docker CLI.

The production app remains unchanged. The existing interfaces are sufficient:

- `-dockz.storageRoot <path>` for an isolated data root,
- `DockZ build-image` for a dedicated VM image without GUI onboarding,
- `DockZ install-docker-cli` if no system Docker CLI is available,
- `build/DockZ.app/Contents/MacOS/DockZ` as the launchable release build,
- the fixed Docker context `dockz` inside a temporary `DOCKER_CONFIG`,
- `{data-root}/docker.sock`, `host.log`, `console.log`, and `builder/build.log`.

The harness will deliberately not become part of `DockzApp test`: the in-process test runner cannot realistically test its own app process, Virtualization.framework, GUI lifecycle, Docker context, or process cleanup.

## 2. Affected Files

| File | Purpose |
|---|---|
| `scripts/vm-smoke-test.sh` | Entry point, isolation, verification steps, timeouts, cleanup, and diagnostics |
| `Makefile` | Convenience targets for build, unit tests, and smoke-test runs |
| `docs/vm-smoke-test.md` | Prerequisites, invocation, timeouts, exit codes, log locations, and known limitations |
| `.github/workflows/vm-smoke.yml` | Separate self-hosted workflow run manually or on a schedule |
| `.github/CONTRIBUTING.md` | Short reference to the new test and its documentation |
| `CHANGELOG.md` | Unreleased entry for the new developer-facing test harness |

`Package.swift`, the existing CI, and production Swift code will not be changed.

## 3. Technical Constraints

### 3.1 Storage Root

`StorageLocation.currentRoot` falls back to `~/.dockz` if the path passed through `-dockz.storageRoot` does not yet exist. The harness must therefore create every data directory itself **before the first app or CLI invocation** and verify that it exists.

The working directory will be kept short, for example `/tmp/dz-smoke.XXXXXX`. This avoids the 103-byte limit for Unix socket paths. The data root will reside beneath it, for example `/tmp/dz-smoke.Ab3X9z/data`.

### 3.2 App and Image Startup

A fresh data root without `disk.img` opens GUI onboarding and does not start a Docker VM. The harness therefore creates the image first using:

```text
DockZ -dockz.storageRoot <data-root> build-image
```

It then verifies that `disk.img` exists. Only after that does the app start normally. GUI onboarding and its associated shell integration are not triggered.

The app bundle is used rather than only `.build/release/DockzApp`, because bundle resources and the signature with `com.apple.security.virtualization` are required for the real VM path.

### 3.3 Docker CLI and Context

The harness's CLI resolution follows `DockerCLI.resolve()`:

1. `/opt/homebrew/bin/docker`
2. `/usr/local/bin/docker`
3. `/usr/bin/docker`
4. `<data-root>/bin/docker`

If no CLI is available, `DockZ install-docker-cli` installs the managed CLI in the test root. The harness then uses the same explicit CLI path as app resolution.

The following applies to all child processes:

- `DOCKER_CONFIG=<data-root>/docker-config`,
- `DOCKER_HOST`, `DOCKER_CONTEXT`, `DOCKER_TLS_VERIFY`, and `DOCKER_CERT_PATH` are removed,
- Docker commands explicitly use `--context dockz`,
- `docker context use` is never run against a user configuration.

The context name `dockz` is safe because the entire context store is temporary.

### 3.4 Readiness

The existence of `docker.sock` is not sufficient evidence of readiness: the socket bridge is opened before the first successful Docker ping.

The harness therefore waits sequentially for:

1. its own app process to be running,
2. `docker.sock` to exist,
3. the `dockz` context to exist in the temporary `DOCKER_CONFIG`,
4. `docker --context dockz info` to succeed.

Only then do the functional checks run.

### 3.5 Bind Mounts

The guest mounts the host home directory at the same absolute path. A directory under `/tmp` or `$TMPDIR` is therefore not available at the identical host path from the VM's perspective.

The bind test directory is created with `mktemp -d "$HOME/.dockz-smoke-bind.XXXXXX"`. The harness verifies within it:

- reading a host file inside the container,
- seeing a file created by the container on the host,
- comparing contents in both directions.

### 3.6 Port Forwarding

The test publishes a container port explicitly on `127.0.0.1`, not `localhost`, so that additional IPv6 `::1` behavior is not tested implicitly. The host port is configurable and defaults to a free, unprivileged port.

Because guest IP resolution, event processing, and port reconciliation are asynchronous, HTTP reachability is checked with retries and its own timeout.

### 3.7 Process and Shell Constraints

- The harness targets `/bin/bash` in the Bash 3.2 version shipped with macOS.
- No associative arrays, `mapfile`, `wait -n`, or Bash-4-only features are used.
- macOS does not reliably provide GNU `timeout`; the harness includes its own watchdog.
- The app is started directly through its bundle binary. Only its own `$!` PID is saved and later terminated.
- `pkill`, `killall`, `docker system prune`, and indiscriminate deletion of other contexts are prohibited.

## 4. Invocation and Configuration

### 4.1 CLI

```text
scripts/vm-smoke-test.sh [--build | --app <DockZ.app>] [--keep-data] [--keep-logs]
```

- With no options, an existing build is used or the documented build process is started if needed.
- `--build` forces `scripts/build-and-bundle-app.sh`.
- `--app` uses an explicit app bundle path.
- `--keep-data` is a debug option that preserves the temporary data root; its path is printed.
- `--keep-logs` preserves the complete step and app logs even on success.

A standard run without debug options cleans up all temporary data.

For convenience, `make smoke-test` rebuilds the app and then runs the harness.
`make smoke-test-existing` reuses the current app build, building only if it is
missing. `make smoke-test-failure` runs the `port-forward` failure-injection
case for cleanup verification.

### 4.2 Environment Variables

| Variable | Default | Description |
|---|---:|---|
| `DOCKZ_SMOKE_IMAGE` | `nginx:1.27.5-alpine` | Versioned ARM64 test image; `latest` is rejected |
| `DOCKZ_SMOKE_PORT` | automatic | Fixed host port for the port test |
| `DOCKZ_SMOKE_BUILD_TIMEOUT` | `900` | Release build in seconds |
| `DOCKZ_SMOKE_IMAGE_BUILD_TIMEOUT` | `2400` | VM image build in seconds |
| `DOCKZ_SMOKE_VM_TIMEOUT` | `300` | App/VM startup in seconds |
| `DOCKZ_SMOKE_DOCKER_TIMEOUT` | `180` | Docker and context readiness in seconds |
| `DOCKZ_SMOKE_COMMAND_TIMEOUT` | `30` | Short Docker commands in seconds |
| `DOCKZ_SMOKE_PULL_TIMEOUT` | `600` | Image pull in seconds |
| `DOCKZ_SMOKE_CHECK_TIMEOUT` | `120` | Individual functional checks in seconds |
| `DOCKZ_SMOKE_PORT_TIMEOUT` | `120` | Port reachability in seconds |
| `DOCKZ_SMOKE_CLEANUP_TIMEOUT` | `60` | Cleanup in seconds |
| `DOCKZ_SMOKE_FAIL_AT` | unset | Acceptance testing only: deliberately fail a named verification step |

The default image will be checked for existence and `linux/arm64` during implementation. The resolved image digest is logged so that a run can be reproducibly identified. An override must also include an explicit tag or digest.

## 5. Execution Flow

### Phase A: Preflight and Build

1. Generate a run ID from timestamp and PID and set `umask 077`.
2. Check for major macOS version 15 or later and `arm64`.
3. Check required tools, including `curl`, `nc`, `mktemp`, `shasum`, `codesign`, and `plutil`; `swift` only when building.
4. Check for an already running DockZ instance. If present, abort in a controlled manner with an environment error without terminating or reusing it.
5. Check for sufficient free disk space and a free host port.
6. Check network access to the required download sources. A network outage detected here is an environment error.
7. Build the app or verify the existing bundle:
   - binary is executable,
   - guest resources are present,
   - `codesign --verify --strict` succeeds,
   - Virtualization entitlement is present.

### Phase B: Isolated Environment

1. Create the work root and data root with `mktemp`; explicitly create and verify the data root.
2. Create `<data-root>/docker-config` as the temporary `DOCKER_CONFIG` and remove inherited Docker targeting variables.
3. Create the bind directory under `$HOME`.
4. Capture the user's initial state:
   - existence and file metadata of `~/.dockz`, without copying contents,
   - active Docker context as a name, if a CLI is available,
   - metadata of the user's Docker configuration, without copying it into artifacts.
5. Define a unique run label and resource names: `com.dockz.smoke.run=<run-id>`.

### Phase C: Bootstrap

1. Create the VM image with `build-image` in the test root and verify `disk.img`.
2. Resolve the Docker CLI or install the managed CLI.
3. Start the app directly with a sanitized environment:
   - `-dockz.storageRoot <data-root>`,
   - `DOCKER_CONFIG=<data-root>/docker-config`,
   - stdout/stderr in dedicated log files,
   - save the PID immediately.
4. Verify early that `host.log`, the lock file, and other runtime data are created in the test root. An unexpected root fallback aborts the run immediately.

### Phase D: Docker Core Path

1. Wait for the VM, socket, context, and `docker info`.
2. Run `docker version` successfully and log compact server information.
3. Pull the test image with an explicit non-`latest` tag.
4. Verify container output and exit code 0.
5. Verify an expected non-zero exit code without treating it as a harness failure.
6. Verify the bind mount in both directions.
7. Create a dedicated network and volume, attach them to a container, and cross-check the volume contents with a second container.
8. Start a web container with `-p 127.0.0.1:<host-port>:80` and verify the HTTP response through `127.0.0.1` with retries.

Every step has a stable name, a timeout, and its own log. `DOCKZ_SMOKE_FAIL_AT=<step>` triggers a controlled failure after the actual check so that the failure path and cleanup can be validated.

### Phase E: Cleanup and Postconditions

The order is mandatory:

1. Stop and remove test containers by explicit names and run label.
2. Remove the test network and test volume.
3. Check for remaining resources with the run label; only these may be collected.
4. Terminate the harness's own app PID with `TERM`, wait for a bounded period, then terminate only that PID with `KILL` and run `wait`.
5. Remove the temporary Docker context by deleting the temporary `DOCKER_CONFIG`.
6. Remove the data root, work root, and bind directory.
7. Verify that the harness's own PID and temporary paths have disappeared.
8. Capture the user state again and compare it with the initial state.

Before every recursive deletion, the path, expected prefix, and run ID are validated. An empty or unexpected path causes an abort instead of `rm -rf`.

## 6. Step Execution, Errors, and Signals

### 6.1 `run_step`

A central `run_step NAME LIMIT COMMAND ...` function wraps every verification step:

- print step start and limit,
- start the command in the background,
- use a watchdog with `TERM`, a short grace period, and `KILL`,
- preserve the command's exit status,
- log success, failure, or timeout with duration,
- emit a unique `STEP_TIMEOUT name=... limit=...` marker on timeout.

A separate assertion function handles expected non-zero exit codes. A timeout of a Docker command additionally triggers label-based cleanup because a terminated CLI process can leave a container behind.

### 6.2 Traps

- `set -euo pipefail`,
- `trap cleanup EXIT`,
- `INT`, `TERM`, and `HUP` set an abort status and call `exit` so that the `EXIT` trap runs exactly once,
- idempotent cleanup guard,
- currently running child process is terminated on a signal,
- original exit code is preserved,
- if cleanup fails after an otherwise successful run, the overall run still ends non-zero.

### 6.3 Exit Codes

| Code | Class | Examples |
|---:|---|---|
| `0` | Success | All checks and cleanup successful |
| `1` | Product/assertion failure | Incorrect output, exit code, bind mount, HTTP, or isolation |
| `2` | Environment failure | Wrong macOS, Intel, missing tool, running DockZ instance, occupied port, no network |
| `3` | Build/bootstrap failure | Release build, image build, or CLI installation failed |
| `124` | Timeout | Named step exceeded its limit |
| `130` / `143` | Interrupted | Manual interrupt or termination |

The final message contains the machine-readable step, failure class, and log location, for example:

```text
DOCKZ_SMOKE_FAILED step=port-forward kind=timeout logs=build/smoke-artifacts/<run-id>
```

## 7. Logs, Diagnostics, and Secrets

Artifacts reside under `build/smoke-artifacts/<run-id>/`:

- `summary.log`: run ID, step, result, duration, and exit code,
- `FAILED_STEP`: name of the failed step,
- one log per verification step,
- app stdout and app stderr,
- on failure, copies of `host.log`, `console*.log`, and `builder/build.log`,
- compact Docker version and server information.

On success, only compact summaries are retained by default. On failure, diagnostic data is retained and its path is printed. The VM disk is not collected as an artifact.

Protection rules:

- no `set -x`,
- no `env` dump,
- no registry logins,
- do not copy Docker configuration, certificates, or context metadata into artifacts,
- no unfiltered `docker context inspect`,
- `umask 077` for working and log files,
- additionally redact text logs before archiving: mask `auth`, `identitytoken`, `password`, `token`, `secret`, `Authorization`, `Bearer`, and URL userinfo.

Redaction is checked with harmless canary strings. It is the second line of defense; the primary defense is not logging sensitive data in the first place.

## 8. CI Integration

The `.github/workflows/vm-smoke.yml` workflow is separate from the existing PR build:

- `workflow_dispatch` and optionally a schedule,
- self-hosted runner with macOS 15, ARM64, and a logged-in GUI session,
- concurrency limited to one smoke run per runner,
- job timeout of 60 minutes,
- diagnostic artifacts only on failure and with limited retention,
- no automatic execution of unreviewed fork PR code on the privileged runner,
- no GitHub-hosted runner until Virtualization.framework and GUI operation are proven there.

The existing `.github/workflows/ci.yml` remains unchanged.

## 9. Verification Strategy

| Requirement | Evidence |
|---|---|
| R1 | Preflight negative cases, `--build`/`--app`, timeout of a named step, exit codes |
| R2 | Before/after comparison of `~/.dockz` and Docker context; verification that all runtime data is created in the test root |
| R3 | Two successful end-to-end runs covering output, exit code, bind mount, volume, network, and loopback port |
| R4 | `DOCKZ_SMOKE_FAIL_AT` in a verification step: non-zero exit, `FAILED_STEP`, retained logs, and complete cleanup |
| R5 | Two consecutive independent runs, documented self-hosted workflow, unchanged existing CI |

In addition, `bash -n` and, if available on the development system, `shellcheck` are run. The actual VM acceptance requires a supported Apple Silicon Mac and cannot be replaced by shell syntax checks.

## 10. Intentional Limitations and Risks

- The harness does not test production graceful shutdown; a dedicated lifecycle spec is planned for that.
- A GUI session is initially assumed for `NSApplication` and Virtualization.framework and must be verified on the self-hosted runner.
- Docker Hub availability and rate limits remain external dependencies; they are classified as environment errors if preflight already detects them.
- A system-wide Docker CLI is used according to the production resolution path. Its path and version are logged so that differences between runners remain explainable.
- Optional production hardening of `StorageLocation` against the silent fallback is not part of this spec. The preliminary `mkdir` is the harness's mandatory countermeasure.