#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

NO_BUILD=0
OUT_DIR="$REPO_ROOT/tests/results/screenshots"
IMAGE_NAME="flex-player-test"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build)
      NO_BUILD=1
      shift
      ;;
    --out)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --out requires a directory path." >&2
        exit 1
      fi
      OUT_DIR="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [--no-build] [--out <dir>]"
      exit 0
      ;;
    *)
      echo "Usage: $0 [--no-build] [--out <dir>]" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/tests/results"

if [[ "$NO_BUILD" -eq 0 ]]; then
  echo "[ux-capture] Building Docker image $IMAGE_NAME..."
  docker build -t "$IMAGE_NAME" -f Dockerfile.test .
elif ! docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
  echo "Error: Docker image '$IMAGE_NAME' not found. Re-run without --no-build to build it." >&2
  exit 1
fi

rm -f "$OUT_DIR"/*.png

LOG_FILE="$REPO_ROOT/tests/results/ux_capture.log"
echo "[ux-capture] Capturing screenshots into $OUT_DIR..."

CID="$(docker create --pull=never --add-host mock-remote.plex.tv:127.0.0.1 --mount "type=bind,src=$OUT_DIR,dst=/out" "$IMAGE_NAME" -input /app/tests/ux_capture)"
trap 'docker rm -f "$CID" >/dev/null 2>&1 || true' EXIT
CONTAINER_RET=0
docker start -a "$CID" > "$LOG_FILE" 2>&1 || CONTAINER_RET=$?
docker rm "$CID" >/dev/null 2>&1 || true
trap - EXIT

if [[ "$CONTAINER_RET" -ne 0 ]] || grep -q "FAIL!" "$LOG_FILE" || ! grep -q "PASS   : .*UxScreenshotCapture::test_capture_ux_screens()" "$LOG_FILE"; then
  echo "[ux-capture] Capture failed (container exit $CONTAINER_RET). See $LOG_FILE:" >&2
  grep -E "FAIL!|QWARN|Error|Totals:" "$LOG_FILE" >&2 || tail -n 40 "$LOG_FILE" >&2
  exit 1
fi

PNG_COUNT="$(find "$OUT_DIR" -maxdepth 1 -type f -name '*.png' -size +0c | wc -l)"
if [[ "$PNG_COUNT" -lt 11 ]]; then
  echo "[ux-capture] Expected at least 11 non-empty PNGs in $OUT_DIR, found $PNG_COUNT." >&2
  exit 1
fi

echo "[ux-capture] Captured $PNG_COUNT screenshot(s):"
find "$OUT_DIR" -maxdepth 1 -type f -name '*.png' -size +0c | sort
