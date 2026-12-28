#!/usr/bin/env bash
set -euo pipefail

# Compute safe parallel C++/QML compilation jobs from live MemAvailable
# so cold GCC/Ninja builds never OOM high-core-count hosts.
MIN_FREE_BUILD_RAM_MB="${MIN_FREE_BUILD_RAM_MB:-8192}"
PER_COMPILE_RAM_MB="${PER_COMPILE_RAM_MB:-2048}"
MAX_BUILD_JOBS="${MAX_BUILD_JOBS:-12}"
MEMINFO_PATH="${MEMINFO_PATH:-/proc/meminfo}"

for var_name in MIN_FREE_BUILD_RAM_MB PER_COMPILE_RAM_MB MAX_BUILD_JOBS; do
    val="${!var_name}"
    if ! [[ "$val" =~ ^[0-9]+$ ]]; then
        echo "Error: $var_name must be a non-negative integer (got '$val')." >&2
        exit 1
    fi
done
if (( PER_COMPILE_RAM_MB < 1 )); then
    echo "Error: PER_COMPILE_RAM_MB must be >= 1 (got '$PER_COMPILE_RAM_MB')." >&2
    exit 1
fi
if (( MAX_BUILD_JOBS < 1 )); then
    echo "Error: MAX_BUILD_JOBS must be >= 1 (got '$MAX_BUILD_JOBS')." >&2
    exit 1
fi

cpus="$(nproc 2>/dev/null || echo 4)"
max_jobs="$cpus"
if (( max_jobs > MAX_BUILD_JOBS )); then
    max_jobs="$MAX_BUILD_JOBS"
fi
if (( max_jobs < 1 )); then
    max_jobs=1
fi

if [[ -r "$MEMINFO_PATH" ]]; then
    avail_mb="$(awk '/^MemAvailable:/ && $2 ~ /^[0-9]+$/ {print int($2/1024); exit}' "$MEMINFO_PATH")"
    if [[ -n "$avail_mb" ]]; then
        usable_mb=$(( avail_mb - MIN_FREE_BUILD_RAM_MB ))
        if (( usable_mb <= 0 )); then
            echo 1
            exit 0
        fi
        ram_jobs=$(( usable_mb / PER_COMPILE_RAM_MB ))
        if (( ram_jobs < 1 )); then
            ram_jobs=1
        fi
        if (( ram_jobs < max_jobs )); then
            max_jobs="$ram_jobs"
        fi
    fi
fi

echo "$max_jobs"
