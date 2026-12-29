#!/bin/bash
set -euo pipefail

# Flex Player - Phys Suite Runner
# Executes GPU/VAAPI/Wayland hardware probes built with -DBUILD_PHYS_PROBES=ON.
# MUST BE RUN IN A WAYLAND SESSION.

if [ -z "${WAYLAND_DISPLAY:-}" ]; then
    echo "ERROR: WAYLAND_DISPLAY is not set. This suite requires an active Wayland session."
    exit 1
fi

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
BIN_DIR="$SCRIPT_DIR/../build/tests/phys"

PROBES=(
    "phys_vaapi"
    "phys_vaapi_wl_connect"
    "phys_hwdec"
    "phys_fps"
    "phys_qt_render"
)

echo "========================================"
echo " Flex Player - Physical Hardware Probes"
echo "========================================"

failed=0
for probe in "${PROBES[@]}"; do
    echo ""
    echo ">>> Running $probe..."
    if [ -f "$BIN_DIR/$probe" ]; then
        if "$BIN_DIR/$probe"; then
            echo "Result: SUCCESS"
        else
            echo "Result: FAILED"
            failed=$((failed + 1))
        fi
    else
        echo "ERROR: Binary $probe not found in $BIN_DIR. Configure with -DBUILD_PHYS_PROBES=ON (e.g., cmake -B build -DBUILD_PHYS_PROBES=ON && cmake --build build)."
        failed=$((failed + 1))
    fi
done

echo ""
echo "========================================"
echo " Hardware Probing Complete ($failed failed)."
echo "========================================"

if [ "$failed" -gt 0 ]; then
    exit 1
fi

