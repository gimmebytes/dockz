# Tasks: VM Smoke Test Harness

## Implementation Plan

- [x] 1. Create the harness skeleton and configuration interface
  - Create `scripts/vm-smoke-test.sh` with Bash-3.2-compatible `set -euo pipefail`.
  - Parse `--build`, `--app`, `--keep-data`, and `--keep-logs` arguments plus the documented `DOCKZ_SMOKE_*` variables.
  - Define the run ID, artifact directory, run label, and exit code classes.
  - Validate image overrides for an explicit non-`latest` tag or digest.
  - Add a `Makefile` with `build`, `test`, `smoke-test`, `smoke-test-existing`, and `smoke-test-failure` targets.
  - _Requirements: R1, R4, R5_

- [x] 2. Implement step execution, timeouts, and failure diagnostics
  - Implement `run_step NAME LIMIT COMMAND ...` with a background process, watchdog, `TERM`/`KILL`, and preservation of exit status.
  - Provide a separate assertion path for expected non-zero exit codes.
  - Produce `summary.log`, step logs, `FAILED_STEP`, duration, and a machine-readable final message.
  - Implement `DOCKZ_SMOKE_FAIL_AT` for acceptance testing of the failure path.
  - Add timeout markers and label-based cleanup after aborted Docker commands.
  - _Requirements: R1, R4_

- [x] 3. Implement preflight and release build verification
  - Check macOS 15+, Apple Silicon, tools, free disk space, host port, and download reachability.
  - Detect an already running DockZ instance and abort in a controlled manner with an environment error without terminating it.
  - Run `--build` through `scripts/build-and-bundle-app.sh`; support `--app` and the default build path.
  - Validate the binary, guest resources, strict code signature, and Virtualization entitlement.
  - Map environment, build, and product failures to the defined exit code classes.
  - _Requirements: R1, R5_

- [x] 4. Implement isolation and the safe cleanup framework
  - Create a short work root under `/tmp` and the data root before every app/CLI invocation, and verify them.
  - Set `<data-root>/docker-config` as the temporary `DOCKER_CONFIG` and remove inherited Docker targeting variables for child processes.
  - Create the bind directory under `$HOME`.
  - Capture the initial state of `~/.dockz`, the active Docker context, and the user's Docker configuration without copying contents.
  - Implement `EXIT` and signal traps, idempotent cleanup, PID management, and validated deletion of only harness-owned paths.
  - _Requirements: R2, R4_

- [x] 5. Implement VM and Docker bootstrap
  - Run `DockZ -dockz.storageRoot <data-root> build-image` with its own timeout and verify `disk.img`.
  - Resolve the Docker CLI in production order and, if needed, run `install-docker-cli` in the test root.
  - Start the app directly through `Contents/MacOS/DockZ` with an isolated environment and save only its own PID.
  - Verify early that the lock, logs, and runtime data are created in the temporary root; treat root fallback as a failure (`verify-isolation`).
  - Wait for the VM socket (`vm-ready`), then the Docker context and successful `docker info` (`docker-ready`), as separate bounded steps.
  - _Requirements: R2, R3_

- [x] 6. Implement Docker core checks
  - Run `docker version` and compact `docker info` evidence through `--context dockz`.
  - Pull the versioned ARM64 image and log the resolved digest.
  - Verify container output and exit code 0.
  - Verify an expected non-zero exit code.
  - Verify a bind mount by reading a host file and cross-checking a guest-created file on the host.
  - Create a dedicated network and volume, attach them to a container, and verify the volume contents with a second container.
  - Publish a web container on `127.0.0.1` and verify HTTP reachability with retries and a timeout.
  - _Requirements: R3_

- [x] 7. Verify complete cleanup and postconditions
  - Remove containers, networks, and volumes explicitly and only through the run label.
  - Check for remaining run resources before stopping the VM.
  - Terminate the harness's own app PID with a bounded `TERM`, then targeted `KILL`, and run `wait`.
  - Remove the temporary context, data root, work root, and bind directory.
  - Verify that the harness's own PID and temporary paths have disappeared.
  - Capture the user state again and report deviations as isolation failures.
  - Make cleanup failures produce a non-zero overall result even after successful checks.
  - _Requirements: R2, R4_

- [x] 8. Add diagnostic processing and secret redaction
  - On failure, copy `host.log`, `console*.log`, `builder/build.log`, and app output into the artifact directory.
  - Explicitly exclude Docker configuration, certificates, and sensitive context data from collection.
  - Implement redaction for token, password, authorization, and URL userinfo patterns.
  - Test redaction with harmless canary strings and ensure that neither `set -x` nor an `env` dump is active.
  - Add the artifact path to success and failure output.
  - _Requirements: R4_

- [x] 9. Add documentation and the self-hosted workflow
  - Write `docs/vm-smoke-test.md` covering prerequisites, GUI session, invocation, timeouts, exit codes, log locations, debug options, and known limitations.
  - Document the `Makefile` targets and the local acceptance checklist.
  - Reference the smoke test from `.github/CONTRIBUTING.md`.
  - Create `.github/workflows/vm-smoke.yml` with `workflow_dispatch`, self-hosted macOS 15 ARM64 labels, concurrency, and a 60-minute timeout.
  - Upload failure artifacts with limited retention; do not allow unreviewed fork PR execution on the runner.
  - Leave the existing `.github/workflows/ci.yml` unchanged.
  - _Requirements: R5_

- [ ] 10. Perform acceptance on a supported Mac
  - Run `bash -n` and, if available, `shellcheck`.
  - Complete two consecutive standard runs successfully and verify their independence.
  - Produce before/after evidence for `~/.dockz` and the active Docker context.
  - Trigger a failure through `DOCKZ_SMOKE_FAIL_AT` and verify the non-zero exit, retained logs, and complete cleanup.
  - Verify at least one timeout path and one manual interruption.
  - Record results, the Docker CLI used, image digest, and any runner-specific details in the documentation.
  - _Requirements: R1, R2, R3, R4, R5, and overall acceptance_
  - Static checks already run in the Linux sandbox: `bash -n`, redaction self-test, timeout and process-tree tests, failure injection, and successful/failed cleanup. The VM-specific steps above remain pending on a supported Mac.

## Definition of Done

- All tasks are implemented and the overall acceptance criteria in `requirements.md` are met.
- A standard run leaves no test VM, containers, networks, volumes, contexts, or temporary data behind.
- An intentionally induced failure produces a non-zero exit code, preserves diagnostic data, and still cleans up completely.
- Product, environment, build, and timeout failures are distinguishable.
- The existing build and unit test CI runs unchanged.