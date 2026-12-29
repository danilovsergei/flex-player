#!/bin/bash
set -euo pipefail

# Configuration
IMAGE_NAME="flex-player-test"
LOCAL_TEST_EXE="./build/flex_player_test"
PARALLEL_JOBS=4
MIN_FREE_RAM_MB="${MIN_FREE_RAM_MB:-6144}"
PER_TEST_RAM_MB="${PER_TEST_RAM_MB:-1024}"
RAM_WARMUP_SEC="${RAM_WARMUP_SEC:-8}"
MEMINFO_PATH="${MEMINFO_PATH:-/proc/meminfo}"
LAUNCH_TIMES=()
POSITIONALS=()
CURRENT_JOBS=0

cleanup_on_signal() {
    trap - INT TERM
    local pids
    pids="$(jobs -p || true)"
    if [[ -n "$pids" ]]; then
        kill $pids 2>/dev/null || true
    fi
    docker ps -q --filter "ancestor=$IMAGE_NAME" | xargs -r docker rm -f >/dev/null 2>&1 || true
    exit 130
}
trap cleanup_on_signal INT TERM

get_available_ram_mb() {
    if [[ ! -r "$MEMINFO_PATH" ]]; then
        return 0
    fi
    awk '/^MemAvailable:/ {print int($2/1024); exit}' "$MEMINFO_PATH"
}

prune_launch_times() {
    local now="$SECONDS"
    local kept=()
    local t
    for t in ${LAUNCH_TIMES[@]+"${LAUNCH_TIMES[@]}"}; do
        if (( now - t < RAM_WARMUP_SEC )); then
            kept+=("$t")
        fi
    done
    LAUNCH_TIMES=(${kept[@]+"${kept[@]}"})
}

can_launch_with_ram() {
    if [[ $CURRENT_JOBS -eq 0 ]]; then
        return 0
    fi
    local avail_mb
    avail_mb="$(get_available_ram_mb)"
    if [[ -z "$avail_mb" ]]; then
        return 0
    fi
    prune_launch_times
    local effective_headroom_mb=$(( avail_mb - MIN_FREE_RAM_MB - (${#LAUNCH_TIMES[@]} * PER_TEST_RAM_MB) ))
    if [[ $effective_headroom_mb -ge $PER_TEST_RAM_MB ]]; then
        return 0
    fi
    return 1
}

# Concurrency Lock (user-scoped to avoid collisions in shared /tmp)
LOCKFILE="${XDG_RUNTIME_DIR:-/tmp}/flex_player_test_suite_$(id -u).lock"
if ! exec 9> "$LOCKFILE"; then
    echo "Error: Could not open lockfile '$LOCKFILE'." >&2
    exit 1
fi
if ! flock -n 9; then
    echo "Error: Another instance of run_headless_suite.sh is already running." >&2
    echo "Please wait for it to finish or kill the previous instance." >&2
    exit 1
fi

# Parse arguments
while [[ "$#" -gt 0 ]]; do
    case "$1" in
        -j|--jobs)
            if [[ "$#" -lt 2 ]] || ! [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
                echo "Error: '$1' requires a positive integer argument." >&2
                exit 1
            fi
            PARALLEL_JOBS="$2"
            shift
            ;;
        *) POSITIONALS+=("$1") ;;
    esac
    shift
done

# 1. Ensure docker image exists
if [[ -z "$(docker images -q "$IMAGE_NAME" 2> /dev/null)" ]]; then
    echo "Error: Docker image '$IMAGE_NAME' not found. Please build it first:" >&2
    echo "docker build -t $IMAGE_NAME -f Dockerfile.test ." >&2
    exit 1
fi

# 2. Get test functions
echo "Scanning for test functions..."
if [[ -x "$LOCAL_TEST_EXE" ]]; then
    FUNCS="$("$LOCAL_TEST_EXE" -platform offscreen -functions 2>&1 | grep "::test_" || true)"
else
    FUNCS="$(docker run --rm --entrypoint /app/build_container/flex_player_test "$IMAGE_NAME" -platform offscreen -functions 2>&1 | grep "::test_" || true)"
    if [[ -z "$FUNCS" ]]; then
        # Qt 6.8.2 (Fedora 40 container) emits empty output for quicktest -functions;
        # fall back to scanning TestCase/FlexMainTestCase root-level test_* functions.
        FUNCS=$(python3 - <<'PYEOF'
import glob, re
for path in sorted(glob.glob("tests/**/tst_*.qml", recursive=True)):
    if ".backup." in path:
        continue
    with open(path, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r'^\s*name:\s*"([^"]+)"', text, re.MULTILINE)
    if not m:
        continue
    suite = m.group(1)
    cleaned = re.sub(
        r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|\x27(?:\\.|[^\x27\\])*\x27',
        lambda mm: "\n" * mm.group(0).count("\n") if mm.group(0).startswith("/*") else " ",
        text,
        flags=re.S,
    )
    depth = 0
    tc_depth = None
    tc_pending = False
    for tok in re.finditer(r"\b(?:TestCase|FlexMainTestCase)\b|[{}]|function\s+(test_[A-Za-z0-9_]+)\s*\(", cleaned):
        s = tok.group(0)
        if s in ("TestCase", "FlexMainTestCase"):
            tc_pending = True
        elif s == "{":
            depth += 1
            if tc_pending and tc_depth is None:
                tc_depth = depth
                tc_pending = False
        elif s == "}":
            if tc_depth is not None and depth == tc_depth:
                tc_depth = None
            depth = max(0, depth - 1)
        elif tc_depth is not None and depth == tc_depth:
            print(f"{suite}::{tok.group(1)}")
PYEOF
)
    fi
fi

if [ -z "$FUNCS" ]; then
    echo "Error: Could not list test functions from $LOCAL_TEST_EXE or $IMAGE_NAME"
    exit 1
fi

# 3. Setup
TOTAL_TESTS=$(echo "$FUNCS" | wc -l)
OUT_DIR="tests/results"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR"/*.log "$OUT_DIR"/*.res
rm -f tests/docker_failed_details.log

echo "--- Starting Weston Headless CI Suite ($TOTAL_TESTS tests) ---"
echo "Parallelism: up to $PARALLEL_JOBS jobs (RAM-aware: reserve ${MIN_FREE_RAM_MB}MB, ~${PER_TEST_RAM_MB}MB/job)"

# 4. Execution Loop

# 3.5 Cleanup any old test containers
echo "Cleaning up any lingering docker containers..."
docker ps -q --filter "ancestor=$IMAGE_NAME" | xargs -r docker rm -f || true
CURRENT_JOBS=0

for FUNC in $FUNCS; do
    FNAME="$(echo "$FUNC" | cut -d'(' -f1)"
    
    if [[ "$FNAME" == *"RealConnectionTest"* ]]; then
        echo "  [ SKIP ] $FNAME (Physical test requires host network)"
        echo "SKIP" > "$OUT_DIR/$FNAME.res"
        continue
    fi
    
    while [[ $CURRENT_JOBS -ge $PARALLEL_JOBS ]] || ! can_launch_with_ram; do
        wait -n || true
        CURRENT_JOBS=$((CURRENT_JOBS - 1))
    done
    LAUNCH_TIMES+=("$SECONDS")

    (
        exec 9>&-
        LOG_FILE="$OUT_DIR/$FNAME.log"
        RES_FILE="$OUT_DIR/$FNAME.res"
        
        # Run test in docker
        local_ret=0
        timeout 120s docker run --rm --memory=2g --pull=never --add-host mock-remote.test:127.0.0.1 "$IMAGE_NAME" "$FNAME" > "$LOG_FILE" 2>&1 || local_ret=$?
        
        if [[ $local_ret -eq 0 ]] && grep -Fq "PASS   : FlexPlayerTest::${FNAME}(" "$LOG_FILE"; then
            echo "PASS" > "$RES_FILE"
            echo "  [ PASS ] $FNAME"
        elif [[ $local_ret -eq 137 ]]; then
            echo "FAIL" > "$RES_FILE"
            echo "  [ FAIL ] $FNAME (exit 137 - possible OOM)"
        else
            echo "FAIL" > "$RES_FILE"
            echo "  [ FAIL ] $FNAME"
        fi
    ) &
    
    CURRENT_JOBS=$((CURRENT_JOBS + 1))
done

# Wait for remaining
wait || true

# 5. Reporting
PASS_COUNT=0
SKIP_COUNT=0
FAIL_COUNT=0
FAILED_LIST=""

echo "--------------------------------------------------------"
echo "Final Summary ($TOTAL_TESTS tests total)"
echo "--------------------------------------------------------"

# We sort to keep it deterministic
for FUNC in $(echo "$FUNCS" | sort); do
    FNAME="$(echo "$FUNC" | cut -d'(' -f1)"
    RES_FILE="$OUT_DIR/$FNAME.res"
    RES_VAL=""
    if [[ -f "$RES_FILE" ]]; then
        RES_VAL="$(cat "$RES_FILE")"
    fi
    if [[ "$RES_VAL" == "PASS" ]]; then
        PASS_COUNT=$((PASS_COUNT + 1))
    elif [[ "$RES_VAL" == "SKIP" ]]; then
        SKIP_COUNT=$((SKIP_COUNT + 1))
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
        FAILED_LIST="$FAILED_LIST\n - $FNAME"
        echo "--- FAILURE IN $FNAME ---" >> tests/docker_failed_details.log
        if [ -f "$OUT_DIR/$FNAME.log" ]; then
            cat "$OUT_DIR/$FNAME.log" >> tests/docker_failed_details.log
        fi
        echo "-------------------------" >> tests/docker_failed_details.log
        if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
            echo "::group::Failure log: $FNAME"
            cat "$OUT_DIR/$FNAME.log" 2>/dev/null || true
            echo "::endgroup::"
        fi
    fi
done

echo "--------------------------------------------------------"
echo "Total: $PASS_COUNT passed, $SKIP_COUNT skipped, $FAIL_COUNT failed"

if [ $FAIL_COUNT -gt 0 ]; then
    echo -e "Failed tests: $FAILED_LIST"
    echo "See tests/docker_failed_details.log for details."
    exit 1
elif [ $PASS_COUNT -eq 0 ]; then
    echo "Error: 0 tests executed (all skipped)."
    exit 1
else
    echo "All $PASS_COUNT executed tests passed ($SKIP_COUNT skipped)!"
    exit 0
fi

