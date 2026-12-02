#!/bin/bash
# Boots the real DockZ app in a disposable data root and verifies the Docker
# core path. Designed for macOS 15+ on Apple Silicon and Bash 3.2.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

umask 077

readonly EXIT_PRODUCT=1
readonly EXIT_ENVIRONMENT=2
readonly EXIT_BUILD=3
readonly EXIT_TIMEOUT=124

readonly DEFAULT_IMAGE="nginx:1.27.5-alpine"
readonly KNOWN_STEPS="redaction-selftest platform-tools network-preflight release-build verify-app install-docker-cli capture-user-state host-port create-vm-image start-app verify-isolation vm-ready docker-ready docker-version docker-info pull-image container-output container-exit-code bind-mount network-volume port-forward"

BUILD_REQUESTED=0
APP_ARG=""
KEEP_DATA=0
KEEP_LOGS=0

usage() {
    cat <<'EOF'
Usage: scripts/vm-smoke-test.sh [options]

Options:
  --build          Rebuild build/DockZ.app before testing.
  --app PATH       Use an existing DockZ.app bundle.
  --keep-data      Keep the temporary VM data and bind directory (debug).
  --keep-logs      Keep verbose step and app logs on success.
  -h, --help       Show this help.

Environment:
  DOCKZ_SMOKE_IMAGE                  Versioned test image (default: nginx:1.27.5-alpine)
  DOCKZ_SMOKE_PORT                   Fixed loopback host port (default: automatic)
  DOCKZ_SMOKE_FAIL_AT                Deliberately fail a named step for cleanup testing
  DOCKZ_SMOKE_*_TIMEOUT              Per-step timeouts in seconds; see docs/vm-smoke-test.md
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build)
            BUILD_REQUESTED=1
            shift
            ;;
        --app)
            if [[ $# -lt 2 ]]; then
                echo "error: --app requires a path" >&2
                exit "$EXIT_ENVIRONMENT"
            fi
            APP_ARG="$2"
            shift 2
            ;;
        --keep-data)
            KEEP_DATA=1
            shift
            ;;
        --keep-logs)
            KEEP_LOGS=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit "$EXIT_ENVIRONMENT"
            ;;
    esac
done

if [[ -n "$APP_ARG" && "$BUILD_REQUESTED" -eq 1 ]]; then
    echo "error: --build and --app are mutually exclusive" >&2
    exit "$EXIT_ENVIRONMENT"
fi

IMAGE="${DOCKZ_SMOKE_IMAGE:-$DEFAULT_IMAGE}"
BUILD_TIMEOUT="${DOCKZ_SMOKE_BUILD_TIMEOUT:-900}"
IMAGE_BUILD_TIMEOUT="${DOCKZ_SMOKE_IMAGE_BUILD_TIMEOUT:-2400}"
VM_TIMEOUT="${DOCKZ_SMOKE_VM_TIMEOUT:-300}"
DOCKER_TIMEOUT="${DOCKZ_SMOKE_DOCKER_TIMEOUT:-180}"
COMMAND_TIMEOUT="${DOCKZ_SMOKE_COMMAND_TIMEOUT:-30}"
PULL_TIMEOUT="${DOCKZ_SMOKE_PULL_TIMEOUT:-600}"
CHECK_TIMEOUT="${DOCKZ_SMOKE_CHECK_TIMEOUT:-120}"
PORT_TIMEOUT="${DOCKZ_SMOKE_PORT_TIMEOUT:-120}"
CLEANUP_TIMEOUT="${DOCKZ_SMOKE_CLEANUP_TIMEOUT:-60}"
FAIL_AT="${DOCKZ_SMOKE_FAIL_AT:-}"

is_positive_integer() {
    [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 ))
}

validate_configuration() {
    local name value
    for name in BUILD_TIMEOUT IMAGE_BUILD_TIMEOUT VM_TIMEOUT DOCKER_TIMEOUT \
                COMMAND_TIMEOUT PULL_TIMEOUT CHECK_TIMEOUT PORT_TIMEOUT CLEANUP_TIMEOUT; do
        value="${!name}"
        if ! is_positive_integer "$value"; then
            echo "error: $name must be a positive integer, got '$value'" >&2
            exit "$EXIT_ENVIRONMENT"
        fi
    done

    if [[ -n "${DOCKZ_SMOKE_PORT:-}" ]]; then
        if ! [[ "$DOCKZ_SMOKE_PORT" =~ ^[0-9]+$ ]] \
           || (( 10#$DOCKZ_SMOKE_PORT < 1024 || 10#$DOCKZ_SMOKE_PORT > 65535 )); then
            echo "error: DOCKZ_SMOKE_PORT must be an unprivileged TCP port (1024-65535)" >&2
            exit "$EXIT_ENVIRONMENT"
        fi
    fi

    if [[ -n "$FAIL_AT" ]]; then
        case " $KNOWN_STEPS " in
            *" $FAIL_AT "*) ;;
            *)
                echo "error: DOCKZ_SMOKE_FAIL_AT='$FAIL_AT' is not a known step" >&2
                echo "known steps: $KNOWN_STEPS" >&2
                exit "$EXIT_ENVIRONMENT"
                ;;
        esac
    fi

    if [[ "$IMAGE" == *@* ]]; then
        if ! [[ "$IMAGE" =~ @sha256:[0-9a-f]{64}$ ]]; then
            echo "error: DOCKZ_SMOKE_IMAGE must use an explicit tag or a full sha256 digest" >&2
            exit "$EXIT_ENVIRONMENT"
        fi
    else
        if ! [[ "$IMAGE" =~ ^.+:[^/]+$ ]]; then
            echo "error: DOCKZ_SMOKE_IMAGE must include an explicit tag (no implicit 'latest')" >&2
            exit "$EXIT_ENVIRONMENT"
        fi
        if [[ "${IMAGE##*:}" == "latest" ]]; then
            echo "error: DOCKZ_SMOKE_IMAGE must not use the 'latest' tag" >&2
            exit "$EXIT_ENVIRONMENT"
        fi
    fi
    if [[ "$IMAGE" =~ [[:space:]] ]]; then
        echo "error: DOCKZ_SMOKE_IMAGE must not contain whitespace" >&2
        exit "$EXIT_ENVIRONMENT"
    fi
}

validate_configuration

RUN_ID="$(date -u +%Y%m%d%H%M%S)-$$"
RUN_LABEL="com.dockz.smoke.run=$RUN_ID"
RESOURCE_PREFIX="dockz-smoke-$RUN_ID"
ARTIFACT_ROOT="$REPO_ROOT/build/smoke-artifacts"
ARTIFACT_DIR="$ARTIFACT_ROOT/$RUN_ID"
SUMMARY_LOG="$ARTIFACT_DIR/summary.log"
STEPS_DIR="$ARTIFACT_DIR/steps"

if ! mkdir -p "$STEPS_DIR"; then
    echo "error: cannot create artifact directory: $STEPS_DIR" >&2
    exit "$EXIT_ENVIRONMENT"
fi
chmod 700 "$ARTIFACT_ROOT" "$ARTIFACT_DIR" "$STEPS_DIR" 2>/dev/null || true
: > "$SUMMARY_LOG"

WORK_ROOT=""
DATA_ROOT=""
DOCKER_CONFIG_DIR=""
BIND_ROOT=""
USER_STATE_BEFORE=""
USER_STATE_AFTER=""
APP_PID=""
CURRENT_CHILD=""
CURRENT_STEP=""
FAILED_STEP=""
FAILURE_KIND=""
FAIL_INJECTION_TRIGGERED=0
CLEANUP_DONE=0
APP_PATH=""
APP_BINARY=""
DOCKER_CLI=""
SYSTEM_CLI_FOUND=0
HOST_PORT=""
BUILD_REQUIRED=0

ORIGINAL_DOCKER_CONFIG="${DOCKER_CONFIG-}"
ORIGINAL_DOCKER_CONTEXT="${DOCKER_CONTEXT-}"
if [[ -n "$ORIGINAL_DOCKER_CONFIG" ]]; then
    USER_DOCKER_CONFIG_DIR="$ORIGINAL_DOCKER_CONFIG"
else
    USER_DOCKER_CONFIG_DIR="$HOME/.docker"
fi

timestamp() {
    date -u +%Y-%m-%dT%H:%M:%SZ
}

summary() {
    printf '%s %s\n' "$(timestamp)" "$*" >> "$SUMMARY_LOG"
}

log_info() {
    printf '%s\n' "$*"
    summary "$*"
}

record_failure() {
    local step="$1" kind="$2" code="$3"
    FAILED_STEP="$step"
    FAILURE_KIND="$kind"
    printf '%s\n' "$step" > "$ARTIFACT_DIR/FAILED_STEP" 2>/dev/null || true
    summary "step=$step result=fail kind=$kind exit=$code"
    printf 'DOCKZ_SMOKE_FAILED step=%s kind=%s logs=%s\n' "$step" "$kind" "$ARTIFACT_DIR" >&2
}

# ---------------------------------------------------------------------------
# Secret redaction

redact_file() {
    local file="$1" tmp
    [[ -f "$file" ]] || return 0
    tmp="${file}.redacting"
    if sed -E \
        -e 's/("auth"[[:space:]]*:[[:space:]]*")[^"]*(")/\1[REDACTED]\2/g' \
        -e 's/("identitytoken"[[:space:]]*:[[:space:]]*")[^"]*(")/\1[REDACTED]\2/g' \
        -e 's/("password"[[:space:]]*:[[:space:]]*")[^"]*(")/\1[REDACTED]\2/g' \
        -e 's/("token"[[:space:]]*:[[:space:]]*")[^"]*(")/\1[REDACTED]\2/g' \
        -e 's/("secret"[[:space:]]*:[[:space:]]*")[^"]*(")/\1[REDACTED]\2/g' \
        -e 's/([Aa]uthorization[[:space:]]*:[[:space:]]*)[^[:cntrl:]]+/\1[REDACTED]/g' \
        -e 's/([Bb]earer[[:space:]]+)[A-Za-z0-9._~+\/-]+/\1[REDACTED]/g' \
        -e 's/([Aa]uth[[:space:]]*[:=][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/g' \
        -e 's/([Ii]dentity[Tt]oken[[:space:]]*[:=][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/g' \
        -e 's/([Pp]assword[[:space:]]*[:=][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/g' \
        -e 's/([Tt]oken[[:space:]]*[:=][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/g' \
        -e 's/([Ss]ecret[[:space:]]*[:=][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/g' \
        -e 's#(://)[^/@[:space:]]+:[^/@[:space:]]+@#\1[REDACTED]@#g' \
        -e 's#(://)[^/@[:space:]]+@#\1[REDACTED]@#g' \
        "$file" > "$tmp"; then
        mv "$tmp" "$file"
    else
        rm -f "$tmp"
        return 1
    fi
}

redaction_selftest() {
    local dir="$WORK_ROOT/redaction-selftest"
    mkdir -p "$dir" || return 1
    cat > "$dir/canary.log" <<'EOF'
{"auth":"canary-auth","identitytoken":"canary-identity","password":"canary-password","token":"canary-token","secret":"canary-secret"}
Authorization: Bearer canary-bearer
password = "canary-password-2"
token=canary-token-2
https://canary-user:canary-pass@example.com/path
https://canary-user-only@example.com/path
EOF
    redact_file "$dir/canary.log" || return 1
    if grep -q 'canary' "$dir/canary.log"; then
        echo "redaction self-test left a canary behind" >&2
        return 1
    fi
    rm -rf "$dir"
    echo "redaction self-test passed"
}

redact_artifacts() {
    local list failed=0 file
    list="$(mktemp /tmp/dockz-redact.XXXXXX)" || return 1
    if ! find "$ARTIFACT_DIR" -type f -print0 > "$list" 2>/dev/null; then
        rm -f "$list"
        return 1
    fi
    while IFS= read -r -d '' file; do
        redact_file "$file" || failed=1
    done < "$list"
    rm -f "$list"
    return "$failed"
}

# ---------------------------------------------------------------------------
# Process execution and timeouts

terminate_process_tree() {
    local pid="$1" signal="$2" pgid="" child
    for child in $(pgrep -P "$pid" 2>/dev/null || true); do
        terminate_process_tree "$child" "$signal"
    done
    pgid="$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ -n "$pgid" && "$pgid" == "$pid" ]]; then
        kill "-$signal" -- "-$pid" 2>/dev/null || true
    else
        kill "-$signal" "$pid" 2>/dev/null || true
    fi
}

process_is_running() {
    local pid="$1" state=""
    kill -0 "$pid" 2>/dev/null || return 1
    state="$(ps -o stat= -p "$pid" 2>/dev/null | tr -d '[:space:]' || true)"
    [[ -n "$state" && "$state" != *Z* ]]
}

# run_with_timeout NAME LIMIT LOG COMMAND...
# Returns the command's status, or 124 when the watchdog fired.
run_with_timeout() {
    local name="$1" limit="$2" log_file="$3"
    shift 3
    local pid="" rc=0 timed_out=0 start now next_beat elapsed
    local monitor_was_set=0

    mkdir -p "$(dirname "$log_file")" 2>/dev/null || return 1
    : >> "$log_file" 2>/dev/null || return 1

    case "$-" in
        *m*) monitor_was_set=1 ;;
    esac
    set -m
    "$@" >> "$log_file" 2>&1 &
    pid=$!
    if [[ "$monitor_was_set" -eq 0 ]]; then
        set +m
    fi
    CURRENT_CHILD="$pid"

    start=$SECONDS
    next_beat=$((start + 15))
    while kill -0 "$pid" 2>/dev/null; do
        now=$SECONDS
        elapsed=$((now - start))
        if (( elapsed >= limit )); then
            timed_out=1
            printf 'watchdog: %s exceeded %ss\n' "$name" "$limit" >> "$log_file"
            terminate_process_tree "$pid" TERM
            local grace=0
            while kill -0 "$pid" 2>/dev/null && (( grace < 5 )); do
                sleep 1
                grace=$((grace + 1))
            done
            if kill -0 "$pid" 2>/dev/null; then
                terminate_process_tree "$pid" KILL
            fi
            break
        fi
        if (( now >= next_beat )); then
            printf '    ... %s still running (%ss)\n' "$name" "$elapsed"
            next_beat=$((now + 15))
        fi
        sleep 1
    done

    if wait "$pid" 2>/dev/null; then
        rc=0
    else
        rc=$?
    fi
    CURRENT_CHILD=""

    if [[ "$timed_out" -eq 1 ]]; then
        printf 'STEP_TIMEOUT name=%s limit=%s\n' "$name" "$limit" >> "$ARTIFACT_DIR/STEP_TIMEOUT" 2>/dev/null || true
        return "$EXIT_TIMEOUT"
    fi
    return "$rc"
}

# run_step NAME LIMIT CLASS COMMAND...
# CLASS is product, environment, or build.
run_step() {
    local name="$1" limit="$2" class="$3"
    shift 3
    local log_file="$STEPS_DIR/$name.log"
    local rc=0 injected=0 start elapsed kind code

    CURRENT_STEP="$name"
    start=$SECONDS
    printf '==> [%s] start (timeout %ss)\n' "$name" "$limit"
    summary "step=$name event=start timeout=$limit"

    if run_with_timeout "$name" "$limit" "$log_file" "$@"; then
        rc=0
    else
        rc=$?
    fi

    if [[ "$rc" -eq 0 && -n "$FAIL_AT" && "$FAIL_AT" == "$name" ]]; then
        printf 'DOCKZ_SMOKE_FAIL_AT injected failure for step %s\n' "$name" >> "$log_file"
        rc=1
        injected=1
        FAIL_INJECTION_TRIGGERED=1
    fi

    elapsed=$((SECONDS - start))
    if [[ "$rc" -eq 0 ]]; then
        printf '    ok (%ss)\n' "$elapsed"
        summary "step=$name result=pass duration=${elapsed}s"
        CURRENT_STEP=""
        return 0
    fi

    if [[ "$rc" -eq "$EXIT_TIMEOUT" ]]; then
        kind="timeout"
        code="$EXIT_TIMEOUT"
    elif [[ "$injected" -eq 1 ]]; then
        kind="injected"
        code="$EXIT_PRODUCT"
    else
        case "$class" in
            environment)
                kind="environment"
                code="$EXIT_ENVIRONMENT"
                ;;
            build)
                kind="build"
                code="$EXIT_BUILD"
                ;;
            *)
                kind="product"
                code="$EXIT_PRODUCT"
                ;;
        esac
    fi

    printf '    FAIL (%s, %ss); log: %s\n' "$kind" "$elapsed" "$log_file" >&2
    summary "step=$name result=fail kind=$kind duration=${elapsed}s exit=$code"
    record_failure "$name" "$kind" "$code"
    exit "$code"
}

on_signal() {
    local signal="$1"
    if [[ -n "${CURRENT_CHILD:-}" ]]; then
        terminate_process_tree "$CURRENT_CHILD" TERM
    fi
    case "$signal" in
        INT) exit 130 ;;
        *) exit 143 ;;
    esac
}

trap 'on_signal INT' INT
trap 'on_signal TERM' TERM
trap 'on_signal HUP' HUP

# ---------------------------------------------------------------------------
# User state and isolation

capture_user_state() {
    local output="$1"
    {
        if [[ -d "$HOME/.dockz" ]]; then
            echo "default-root=present"
            find "$HOME/.dockz" -exec stat -f 'dockz|%HT|%z|%m|%N' {} \; 2>/dev/null | LC_ALL=C sort || true
        elif [[ -e "$HOME/.dockz" ]]; then
            stat -f 'default-root-file|%HT|%z|%m|%N' "$HOME/.dockz" 2>/dev/null || echo "default-root=unknown"
        else
            echo "default-root=absent"
        fi

        if [[ -f "$USER_DOCKER_CONFIG_DIR/config.json" ]]; then
            stat -f 'docker-config|%HT|%z|%m|%N' "$USER_DOCKER_CONFIG_DIR/config.json" 2>/dev/null || echo "docker-config=unknown"
        else
            echo "docker-config=absent"
        fi

        if [[ -d "$USER_DOCKER_CONFIG_DIR/contexts" ]]; then
            find "$USER_DOCKER_CONFIG_DIR/contexts" -exec stat -f 'context|%HT|%z|%m|%N' {} \; 2>/dev/null | LC_ALL=C sort || true
        else
            echo "contexts=absent"
        fi
    } > "$output"
}

capture_user_state_with_context() {
    local output="$1" context=""
    capture_user_state "$output" || return 1
    if [[ -n "$DOCKER_CLI" && ( -f "$USER_DOCKER_CONFIG_DIR/config.json" || -d "$USER_DOCKER_CONFIG_DIR/contexts" ) ]]; then
        if [[ -n "$ORIGINAL_DOCKER_CONTEXT" ]]; then
            context="$(DOCKER_CONFIG="$USER_DOCKER_CONFIG_DIR" DOCKER_CONTEXT="$ORIGINAL_DOCKER_CONTEXT" \
                "$DOCKER_CLI" context show 2>/dev/null)" || context="unavailable"
        else
            context="$(DOCKER_CONFIG="$USER_DOCKER_CONFIG_DIR" \
                "$DOCKER_CLI" context show 2>/dev/null)" || context="unavailable"
        fi
    else
        context="default-no-config"
    fi
    printf 'active-context=%s\n' "$context" >> "$output"
}

# ---------------------------------------------------------------------------
# Preflight and app/CLI setup

require_tool() {
    local tool="$1"
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "missing required tool: $tool" >&2
        return 1
    fi
}

preflight_platform_tools() {
    local version major tool path free_kb
    if [[ "$(uname -s)" != "Darwin" ]]; then
        echo "this smoke test requires macOS 15+ on Apple Silicon" >&2
        return 1
    fi
    version="$(sw_vers -productVersion 2>/dev/null)" || {
        echo "cannot determine macOS version" >&2
        return 1
    }
    major="${version%%.*}"
    if ! [[ "$major" =~ ^[0-9]+$ ]] || (( major < 15 )); then
        echo "macOS 15 or later is required (found $version)" >&2
        return 1
    fi
    if [[ "$(uname -m)" != "arm64" ]] && [[ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != "1" ]]; then
        echo "Apple Silicon is required" >&2
        return 1
    fi

    for tool in curl nc mktemp shasum codesign plutil find stat pgrep awk sed grep; do
        require_tool "$tool" || return 1
    done
    if [[ "$BUILD_REQUIRED" -eq 1 ]]; then
        for tool in swift git security iconutil strip; do
            require_tool "$tool" || return 1
        done
        if [[ ! -x /usr/libexec/PlistBuddy ]]; then
            echo "missing required tool: /usr/libexec/PlistBuddy" >&2
            return 1
        fi
    fi

    for path in /tmp "$HOME" "$REPO_ROOT"; do
        free_kb="$(df -k -P "$path" 2>/dev/null | awk 'NR==2 {print $4}')"
        if ! [[ "$free_kb" =~ ^[0-9]+$ ]]; then
            echo "cannot determine free disk space for $path" >&2
            return 1
        fi
        if (( free_kb < 10485760 )); then
            echo "at least 10 GiB free disk space is required on $path" >&2
            return 1
        fi
    done

    if pgrep -x DockZ >/dev/null 2>&1; then
        echo "a DockZ instance is already running; refusing to touch it" >&2
        return 1
    fi

    echo "macOS $version, arm64, required tools and disk space OK"
}

resolve_system_docker_cli() {
    local candidate
    for candidate in /opt/homebrew/bin/docker /usr/local/bin/docker /usr/bin/docker; do
        if [[ -x "$candidate" ]]; then
            DOCKER_CLI="$candidate"
            SYSTEM_CLI_FOUND=1
            echo "using system Docker CLI: $candidate"
            return 0
        fi
    done
    if [[ -x "$DATA_ROOT/bin/docker" ]]; then
        DOCKER_CLI="$DATA_ROOT/bin/docker"
        SYSTEM_CLI_FOUND=0
        echo "using managed Docker CLI: $DOCKER_CLI"
        return 0
    fi
    SYSTEM_CLI_FOUND=0
    return 1
}

image_uses_docker_hub() {
    local first="${IMAGE%%/*}"
    if [[ "$IMAGE" != */* ]]; then
        return 0
    fi
    [[ "$first" != *.* && "$first" != *:* ]]
}

check_url() {
    local url="$1"
    curl -sS -o /dev/null -I --connect-timeout 5 --max-time 20 "$url" >/dev/null 2>&1
}

network_preflight() {
    local url
    if ! check_url "https://dl-cdn.alpinelinux.org/alpine/v3.22/releases/aarch64/netboot/"; then
        echo "cannot reach required download source: Alpine netboot" >&2
        return 1
    fi
    echo "reachable: Alpine netboot"

    if [[ "$BUILD_REQUIRED" -eq 1 || "$SYSTEM_CLI_FOUND" -eq 0 ]]; then
        if ! check_url "https://github.com"; then
            echo "cannot reach required download source: https://github.com" >&2
            return 1
        fi
        echo "reachable: https://github.com"
    fi

    if [[ "$SYSTEM_CLI_FOUND" -eq 0 ]]; then
        if ! check_url "https://download.docker.com"; then
            echo "cannot reach required download source: https://download.docker.com" >&2
            return 1
        fi
        echo "reachable: https://download.docker.com"
    fi

    if image_uses_docker_hub; then
        for url in "https://registry-1.docker.io/v2/" "https://auth.docker.io/"; do
            if ! check_url "$url"; then
                echo "cannot reach Docker Hub: $url" >&2
                return 1
            fi
            echo "reachable: $url"
        done
    fi
}

verify_app_bundle() {
    if [[ ! -x "$APP_BINARY" ]]; then
        echo "app binary is not executable: $APP_BINARY" >&2
        return 1
    fi
    if [[ ! -f "$APP_PATH/Contents/Resources/guest/provision-inside-vm.sh" ]]; then
        echo "app bundle is missing guest resources: $APP_PATH" >&2
        return 1
    fi
    if ! codesign --verify --strict "$APP_PATH"; then
        echo "code signature verification failed: $APP_PATH" >&2
        return 1
    fi
    local entitlements=""
    if ! entitlements="$(codesign -d --entitlements :- "$APP_PATH" 2>&1)"; then
        echo "could not read app entitlements" >&2
        return 1
    fi
    if [[ "$entitlements" != *com.apple.security.virtualization* ]]; then
        echo "app is missing com.apple.security.virtualization entitlement" >&2
        return 1
    fi
    echo "verified app bundle: $APP_PATH"
}

install_managed_docker_cli() {
    "$APP_BINARY" -dockz.storageRoot "$DATA_ROOT" install-docker-cli || return 1
    if [[ ! -x "$DATA_ROOT/bin/docker" ]]; then
        echo "managed Docker CLI was not installed" >&2
        return 1
    fi
    echo "managed Docker CLI installed"
}

select_host_port() {
    local candidate i
    if [[ -n "${DOCKZ_SMOKE_PORT:-}" ]]; then
        if nc -z -w 1 127.0.0.1 "$DOCKZ_SMOKE_PORT" >/dev/null 2>&1; then
            echo "host port $DOCKZ_SMOKE_PORT is already in use" >&2
            return 1
        fi
        printf '%s\n' "$DOCKZ_SMOKE_PORT" > "$WORK_ROOT/host-port"
        echo "using host port $DOCKZ_SMOKE_PORT"
        return 0
    fi

    for ((i = 0; i < 100; i++)); do
        candidate=$((20000 + ($$ + i * 137) % 20000))
        if ! nc -z -w 1 127.0.0.1 "$candidate" >/dev/null 2>&1; then
            printf '%s\n' "$candidate" > "$WORK_ROOT/host-port"
            echo "using host port $candidate"
            return 0
        fi
    done
    echo "could not find a free loopback host port" >&2
    return 1
}

build_vm_image() {
    "$APP_BINARY" -dockz.storageRoot "$DATA_ROOT" build-image || return 1
    if [[ ! -f "$DATA_ROOT/disk.img" ]]; then
        echo "build-image completed without creating disk.img" >&2
        return 1
    fi
    echo "VM image created: $DATA_ROOT/disk.img"
}

start_app_process() {
    local pid=""
    "$APP_BINARY" -dockz.storageRoot "$DATA_ROOT" \
        >> "$ARTIFACT_DIR/app-stdout.log" 2>> "$ARTIFACT_DIR/app-stderr.log" &
    pid=$!
    printf '%s\n' "$pid" > "$WORK_ROOT/app.pid"
    sleep 2
    if ! process_is_running "$pid"; then
        local rc=0
        wait "$pid" 2>/dev/null || rc=$?
        echo "DockZ exited during startup with status $rc" >&2
        return 1
    fi
    echo "DockZ started with pid $pid"
}

docker_cmd() {
    "$DOCKER_CLI" --context dockz "$@"
}

verify_isolated_runtime() {
    local waited=0
    while (( waited < 30 )); do
        if [[ -f "$DATA_ROOT/host.log" && -f "$DATA_ROOT/.dockz.lock" ]]; then
            echo "runtime lock and host log are inside $DATA_ROOT"
            return 0
        fi
        if [[ -n "$APP_PID" ]] && ! process_is_running "$APP_PID"; then
            echo "DockZ exited before isolated runtime files appeared" >&2
            return 1
        fi
        sleep 1
        waited=$((waited + 1))
    done
    echo "expected host.log and .dockz.lock in $DATA_ROOT; possible storage-root fallback" >&2
    return 1
}

wait_for_vm() {
    while true; do
        if [[ -n "$APP_PID" ]] && ! process_is_running "$APP_PID"; then
            echo "DockZ exited before the VM socket appeared" >&2
            return 1
        fi
        if [[ -S "$DATA_ROOT/docker.sock" ]]; then
            echo "VM socket is present"
            return 0
        fi
        sleep 2
    done
}

wait_for_docker() {
    while true; do
        if [[ -n "$APP_PID" ]] && ! process_is_running "$APP_PID"; then
            echo "DockZ exited before Docker became ready" >&2
            return 1
        fi
        if [[ -S "$DATA_ROOT/docker.sock" ]]; then
            if docker_cmd context inspect dockz >/dev/null 2>&1 \
               && docker_cmd info --format 'Server={{.ServerVersion}}' >/dev/null 2>&1; then
                echo "Docker is ready"
                return 0
            fi
        fi
        sleep 2
    done
}

# ---------------------------------------------------------------------------
# Docker checks

docker_version_check() {
    docker_cmd version
    docker_cmd version --format 'client={{.Client.Version}} server={{.Server.Version}}'
}

docker_info_check() {
    docker_cmd info --format 'server={{.ServerVersion}} os={{.OSType}} arch={{.Architecture}}'
}

pull_image_check() {
    local os_arch digest_info
    docker_cmd pull --platform linux/arm64 "$IMAGE" || return 1
    os_arch="$(docker_cmd image inspect --format '{{.Os}}/{{.Architecture}}' "$IMAGE")" || return 1
    echo "image platform: $os_arch"
    if [[ "$os_arch" != "linux/arm64" ]]; then
        echo "expected linux/arm64 image, got $os_arch" >&2
        return 1
    fi
    digest_info="$(docker_cmd image inspect --format 'ID={{.Id}} RepoDigests={{json .RepoDigests}}' "$IMAGE")" || return 1
    printf '%s\n' "$digest_info"
    printf '%s\n' "$digest_info" > "$ARTIFACT_DIR/image-digest.txt"
}

container_output_check() {
    local marker="dockz-smoke-marker-$RUN_ID" output
    output="$(docker_cmd run --rm --label "$RUN_LABEL" --name "$RESOURCE_PREFIX-output" \
        "$IMAGE" sh -c "echo $marker")" || return 1
    printf '%s\n' "$output"
    [[ "$output" == *"$marker"* ]]
}

container_exit_code_check() {
    local rc=0
    docker_cmd run --rm --label "$RUN_LABEL" --name "$RESOURCE_PREFIX-exit" \
        "$IMAGE" sh -c 'exit 42' >/dev/null 2>&1 || rc=$?
    echo "container exit code: $rc (expected 42)"
    [[ "$rc" -eq 42 ]]
}

bind_mount_check() {
    local host_file="$BIND_ROOT/host.txt" guest_file="$BIND_ROOT/guest.txt"
    local output guest_content attempt
    printf 'host-%s\n' "$RUN_ID" > "$host_file" || return 1
    rm -f "$guest_file"
    output="$(docker_cmd run --rm --label "$RUN_LABEL" --name "$RESOURCE_PREFIX-bind" \
        -e "SMOKE_MARKER=$RUN_ID" \
        --mount "type=bind,src=$BIND_ROOT,dst=/mnt/dockz-smoke" \
        "$IMAGE" sh -c 'cat /mnt/dockz-smoke/host.txt; printf "guest-%s\n" "$SMOKE_MARKER" > /mnt/dockz-smoke/guest.txt')" || return 1
    printf '%s\n' "$output"
    [[ "$output" == *"host-$RUN_ID"* ]] || return 1

    for ((attempt = 0; attempt < 10; attempt++)); do
        [[ -f "$guest_file" ]] && break
        sleep 1
    done
    if [[ ! -f "$guest_file" ]]; then
        echo "guest file did not appear on the host" >&2
        return 1
    fi
    guest_content="$(cat "$guest_file")"
    echo "guest file content: $guest_content"
    [[ "$guest_content" == "guest-$RUN_ID" ]]
}

network_volume_check() {
    local network_name="$RESOURCE_PREFIX-net"
    local volume_name="$RESOURCE_PREFIX-vol"
    local output

    docker_cmd network create --label "$RUN_LABEL" "$network_name" >/dev/null || return 1
    docker_cmd volume create --label "$RUN_LABEL" "$volume_name" >/dev/null || return 1

    docker_cmd run --rm --label "$RUN_LABEL" --name "$RESOURCE_PREFIX-volume-write" \
        --network "$network_name" -e "SMOKE_MARKER=$RUN_ID" \
        -v "$volume_name:/data" "$IMAGE" \
        sh -c 'printf "%s\n" "$SMOKE_MARKER" > /data/probe.txt' || return 1

    output="$(docker_cmd run --rm --label "$RUN_LABEL" --name "$RESOURCE_PREFIX-volume-read" \
        --network "$network_name" -v "$volume_name:/data:ro" "$IMAGE" \
        sh -c 'cat /data/probe.txt')" || return 1
    printf 'volume content: %s\n' "$output"
    [[ "$output" == "$RUN_ID" ]]
}

port_forward_check() {
    local response="$ARTIFACT_DIR/port-response.html"
    local container_name="$RESOURCE_PREFIX-web"
    local deadline=$((SECONDS + PORT_TIMEOUT - 10))

    docker_cmd run -d --rm --label "$RUN_LABEL" --name "$container_name" \
        -p "127.0.0.1:$HOST_PORT:80" "$IMAGE" >/dev/null || return 1

    while (( SECONDS < deadline )); do
        if curl -fsS --noproxy '*' --max-time 5 -o "$response" "http://127.0.0.1:$HOST_PORT/" 2>/dev/null; then
            if [[ -s "$response" ]] && grep -qi 'nginx' "$response"; then
                echo "loopback HTTP check passed on 127.0.0.1:$HOST_PORT"
                return 0
            fi
        fi
        sleep 2
    done

    echo "loopback HTTP check did not succeed on 127.0.0.1:$HOST_PORT" >&2
    echo "final curl attempt:" >&2
    curl -sS --noproxy '*' --max-time 5 -o "$response" "http://127.0.0.1:$HOST_PORT/" >&2 || true
    echo "container state and ports:" >&2
    docker_cmd inspect --format 'state={{.State.Status}} ports={{json .NetworkSettings.Ports}}' \
        "$container_name" >&2 || true
    echo "docker port:" >&2
    docker_cmd port "$container_name" >&2 || true
    echo "container logs:" >&2
    docker_cmd logs "$container_name" >&2 || true
    return 1
}

# ---------------------------------------------------------------------------
# Cleanup

cleanup_docker_resources() {
    local failed=0 ids id
    if [[ -z "$DOCKER_CLI" || ! -S "$DATA_ROOT/docker.sock" ]]; then
        echo "docker socket unavailable; no Docker resource cleanup needed"
        return 0
    fi

    ids="$(docker_cmd ps -aq --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    for id in $ids; do
        docker_cmd rm -f "$id" >/dev/null 2>&1 || failed=1
    done

    ids="$(docker_cmd network ls -q --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    for id in $ids; do
        docker_cmd network rm "$id" >/dev/null 2>&1 || failed=1
    done

    ids="$(docker_cmd volume ls -q --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    for id in $ids; do
        docker_cmd volume rm "$id" >/dev/null 2>&1 || failed=1
    done

    ids="$(docker_cmd ps -aq --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    if [[ -n "$ids" ]]; then
        echo "containers with run label remain: $ids" >&2
        failed=1
    fi
    ids="$(docker_cmd network ls -q --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    if [[ -n "$ids" ]]; then
        echo "networks with run label remain: $ids" >&2
        failed=1
    fi
    ids="$(docker_cmd volume ls -q --filter "label=$RUN_LABEL" 2>/dev/null)" || failed=1
    if [[ -n "$ids" ]]; then
        echo "volumes with run label remain: $ids" >&2
        failed=1
    fi
    return "$failed"
}

stop_app_process() {
    local command_line="" waited=0
    if [[ -z "$APP_PID" ]]; then
        return 0
    fi
    if ! process_is_running "$APP_PID"; then
        wait "$APP_PID" 2>/dev/null || true
        return 0
    fi

    command_line="$(ps -p "$APP_PID" -o command= 2>/dev/null || true)"
    if [[ "$command_line" != *"$APP_BINARY"* ]]; then
        echo "refusing to kill pid $APP_PID: command does not match $APP_BINARY" >&2
        return 1
    fi

    kill -TERM "$APP_PID" 2>/dev/null || true
    while process_is_running "$APP_PID" && (( waited < CLEANUP_TIMEOUT )); do
        sleep 1
        waited=$((waited + 1))
    done
    if process_is_running "$APP_PID"; then
        kill -KILL "$APP_PID" 2>/dev/null || true
    fi
    wait "$APP_PID" 2>/dev/null || true
    if process_is_running "$APP_PID"; then
        echo "DockZ pid $APP_PID is still running" >&2
        return 1
    fi
    echo "DockZ pid $APP_PID stopped"
}

collect_diagnostics() {
    local diagnostics="$ARTIFACT_DIR/diagnostics" file
    mkdir -p "$diagnostics" 2>/dev/null || return 0
    if [[ -n "$DATA_ROOT" ]]; then
        for file in "$DATA_ROOT/host.log" "$DATA_ROOT/console.log" "$DATA_ROOT/builder/build.log"; do
            if [[ -f "$file" ]]; then
                cp -p "$file" "$diagnostics/" 2>/dev/null || true
            fi
        done
        for file in "$DATA_ROOT"/console.*.log; do
            if [[ -f "$file" ]]; then
                cp -p "$file" "$diagnostics/" 2>/dev/null || true
            fi
        done
    fi
}

remove_temp_paths() {
    local failed=0
    if [[ -n "$DOCKER_CONFIG_DIR" && -e "$DOCKER_CONFIG_DIR" ]]; then
        case "$DOCKER_CONFIG_DIR" in
            "$DATA_ROOT"/docker-config)
                rm -rf "$DOCKER_CONFIG_DIR" 2>/dev/null || failed=1
                ;;
            *)
                echo "refusing to remove unexpected Docker config path: $DOCKER_CONFIG_DIR" >&2
                failed=1
                ;;
        esac
    fi

    if [[ -n "$BIND_ROOT" && -e "$BIND_ROOT" ]]; then
        case "$BIND_ROOT" in
            "$HOME"/.dockz-smoke-bind.??????)
                rm -rf "$BIND_ROOT" 2>/dev/null || failed=1
                ;;
            *)
                echo "refusing to remove unexpected bind path: $BIND_ROOT" >&2
                failed=1
                ;;
        esac
    fi

    if [[ -n "$WORK_ROOT" && -e "$WORK_ROOT" ]]; then
        case "$WORK_ROOT" in
            /tmp/dz-smoke.??????)
                rm -rf "$WORK_ROOT" 2>/dev/null || failed=1
                ;;
            *)
                echo "refusing to remove unexpected work path: $WORK_ROOT" >&2
                failed=1
                ;;
        esac
    fi

    [[ ! -e "$DOCKER_CONFIG_DIR" ]] || failed=1
    [[ ! -e "$BIND_ROOT" ]] || failed=1
    [[ ! -e "$WORK_ROOT" ]] || failed=1
    return "$failed"
}

cleanup() {
    local original_rc=$?
    trap - EXIT INT TERM HUP
    if [[ "$CLEANUP_DONE" -eq 1 ]]; then
        exit "$original_rc"
    fi
    CLEANUP_DONE=1
    set +e

    local cleanup_failed=0 final_rc

    if [[ -z "$APP_PID" && -n "$WORK_ROOT" && -f "$WORK_ROOT/app.pid" ]]; then
        APP_PID="$(cat "$WORK_ROOT/app.pid" 2>/dev/null || true)"
    fi

    if [[ -n "$DOCKER_CLI" && -n "$DATA_ROOT" && -S "$DATA_ROOT/docker.sock" ]]; then
        run_with_timeout "cleanup-docker" "$CLEANUP_TIMEOUT" "$STEPS_DIR/cleanup-docker.log" \
            cleanup_docker_resources || cleanup_failed=1
    fi

    if [[ -n "$APP_PID" ]]; then
        run_with_timeout "stop-app" "$((CLEANUP_TIMEOUT + 15))" "$STEPS_DIR/stop-app.log" \
            stop_app_process || cleanup_failed=1
    fi

    if [[ -n "$USER_STATE_BEFORE" && -f "$USER_STATE_BEFORE" ]]; then
        USER_STATE_AFTER="$WORK_ROOT/user-state-after.txt"
        capture_user_state_with_context "$USER_STATE_AFTER" || cleanup_failed=1
        if [[ -f "$USER_STATE_AFTER" ]]; then
            if diff -u "$USER_STATE_BEFORE" "$USER_STATE_AFTER" > "$ARTIFACT_DIR/isolation.diff" 2>/dev/null; then
                echo "unchanged" > "$ARTIFACT_DIR/isolation.log"
            else
                echo "changed" > "$ARTIFACT_DIR/isolation.log"
                cleanup_failed=1
            fi
        else
            cleanup_failed=1
        fi
    fi

    collect_diagnostics

    if [[ "$KEEP_DATA" -eq 1 ]]; then
        printf 'Kept test data: %s\n' "$WORK_ROOT"
        [[ -z "$BIND_ROOT" ]] || printf 'Kept bind directory: %s\n' "$BIND_ROOT"
    else
        remove_temp_paths || cleanup_failed=1
    fi

    redact_artifacts || cleanup_failed=1

    if [[ "$original_rc" -ne 0 ]]; then
        final_rc="$original_rc"
    elif [[ "$cleanup_failed" -ne 0 ]]; then
        final_rc="$EXIT_PRODUCT"
    else
        final_rc=0
    fi

    if [[ "$final_rc" -ne 0 ]]; then
        if [[ ! -f "$ARTIFACT_DIR/FAILED_STEP" ]]; then
            printf '%s\n' "${FAILED_STEP:-${CURRENT_STEP:-cleanup}}" > "$ARTIFACT_DIR/FAILED_STEP" 2>/dev/null || true
        fi
        if [[ -z "$FAILURE_KIND" ]]; then
            FAILURE_KIND="cleanup"
        fi
        if [[ "$original_rc" -eq 0 ]]; then
            summary "step=cleanup result=fail kind=$FAILURE_KIND"
        fi
        printf 'DOCKZ_SMOKE_FAILED step=%s kind=%s logs=%s\n' \
            "${FAILED_STEP:-${CURRENT_STEP:-cleanup}}" "$FAILURE_KIND" "$ARTIFACT_DIR" >&2
    else
        if [[ "$KEEP_LOGS" -eq 0 ]]; then
            rm -rf "$STEPS_DIR" "$ARTIFACT_DIR/diagnostics" \
                "$ARTIFACT_DIR/app-stdout.log" "$ARTIFACT_DIR/app-stderr.log" \
                "$ARTIFACT_DIR/isolation.diff" 2>/dev/null || true
        fi
        summary "result=pass"
        printf 'DOCKZ_SMOKE_OK logs=%s\n' "$ARTIFACT_DIR"
    fi

    exit "$final_rc"
}

trap cleanup EXIT

# ---------------------------------------------------------------------------
# Main

resolve_app_path() {
    if [[ -n "$APP_ARG" ]]; then
        if [[ ! -d "$APP_ARG" ]]; then
            echo "error: app bundle does not exist: $APP_ARG" >&2
            record_failure "app-path" "environment" "$EXIT_ENVIRONMENT"
            exit "$EXIT_ENVIRONMENT"
        fi
        APP_PATH="$(cd "$APP_ARG" && pwd)"
        BUILD_REQUIRED=0
    else
        APP_PATH="$REPO_ROOT/build/DockZ.app"
        if [[ "$BUILD_REQUESTED" -eq 1 || ! -d "$APP_PATH" ]]; then
            BUILD_REQUIRED=1
        fi
    fi
    APP_BINARY="$APP_PATH/Contents/MacOS/DockZ"
}

init_work_dirs() {
    WORK_ROOT="$(mktemp -d /tmp/dz-smoke.XXXXXX)" || {
        echo "error: cannot create temporary work directory" >&2
        record_failure "workspace" "environment" "$EXIT_ENVIRONMENT"
        exit "$EXIT_ENVIRONMENT"
    }
    DATA_ROOT="$WORK_ROOT/data"
    DOCKER_CONFIG_DIR="$DATA_ROOT/docker-config"
    if ! mkdir -p "$DATA_ROOT" "$DOCKER_CONFIG_DIR"; then
        echo "error: cannot create isolated data directories" >&2
        record_failure "workspace" "environment" "$EXIT_ENVIRONMENT"
        exit "$EXIT_ENVIRONMENT"
    fi
    BIND_ROOT="$(mktemp -d "$HOME/.dockz-smoke-bind.XXXXXX")" || {
        echo "error: cannot create bind-mount directory under \$HOME" >&2
        record_failure "workspace" "environment" "$EXIT_ENVIRONMENT"
        exit "$EXIT_ENVIRONMENT"
    }
    USER_STATE_BEFORE="$WORK_ROOT/user-state-before.txt"
}

resolve_app_path
init_work_dirs

run_step redaction-selftest 10 product redaction_selftest
run_step platform-tools 30 environment preflight_platform_tools

if resolve_system_docker_cli; then
    :
fi
run_step network-preflight 120 environment network_preflight

if [[ "$BUILD_REQUIRED" -eq 1 ]]; then
    run_step release-build "$BUILD_TIMEOUT" build "$REPO_ROOT/scripts/build-and-bundle-app.sh"
fi
run_step verify-app 60 build verify_app_bundle

if [[ -z "$DOCKER_CLI" ]]; then
    run_step install-docker-cli "$BUILD_TIMEOUT" build install_managed_docker_cli
    DOCKER_CLI="$DATA_ROOT/bin/docker"
fi

run_step capture-user-state 30 environment capture_user_state_with_context "$USER_STATE_BEFORE"

unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH DOCKER_CONTEXT \
      DOCKER_API_VERSION DOCKER_DEFAULT_PLATFORM DOCKER_CLIENT_TIMEOUT
export DOCKER_CONFIG="$DOCKER_CONFIG_DIR"

run_step host-port 30 environment select_host_port
HOST_PORT="$(cat "$WORK_ROOT/host-port")"

run_step create-vm-image "$IMAGE_BUILD_TIMEOUT" build build_vm_image
run_step start-app 30 product start_app_process
APP_PID="$(cat "$WORK_ROOT/app.pid")"

run_step verify-isolation 30 product verify_isolated_runtime
run_step vm-ready "$VM_TIMEOUT" product wait_for_vm
run_step docker-ready "$DOCKER_TIMEOUT" product wait_for_docker
run_step docker-version "$COMMAND_TIMEOUT" product docker_version_check
run_step docker-info "$COMMAND_TIMEOUT" product docker_info_check
run_step pull-image "$PULL_TIMEOUT" product pull_image_check
run_step container-output "$CHECK_TIMEOUT" product container_output_check
run_step container-exit-code "$CHECK_TIMEOUT" product container_exit_code_check
run_step bind-mount "$CHECK_TIMEOUT" product bind_mount_check
run_step network-volume "$CHECK_TIMEOUT" product network_volume_check
run_step port-forward "$PORT_TIMEOUT" product port_forward_check

if [[ -n "$FAIL_AT" && "$FAIL_INJECTION_TRIGGERED" -eq 0 ]]; then
    record_failure "$FAIL_AT" "not-executed" "$EXIT_PRODUCT"
    exit "$EXIT_PRODUCT"
fi

log_info "All VM smoke checks passed"
exit 0