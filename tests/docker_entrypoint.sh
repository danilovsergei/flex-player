#!/bin/bash
export XDG_RUNTIME_DIR=/tmp/runtime-root
mkdir -p "$XDG_RUNTIME_DIR"
chmod 0700 "$XDG_RUNTIME_DIR"

export WAYLAND_DISPLAY=wayland-0
export QT_QPA_PLATFORM=wayland
if [ "$FLEX_PLAYER_TEST_MODE" = "0" ]; then unset FLEX_PLAYER_TEST_MODE; elif [ -z "$FLEX_PLAYER_TEST_MODE" ]; then export FLEX_PLAYER_TEST_MODE=1; fi
export LIBGL_ALWAYS_SOFTWARE=1
export QT_QUICK_BACKEND=software
export QT_LOGGING_RULES="qt.qpa.*=false;qt.wayland*=false"

# Start Weston in background
weston --backend=headless --socket=wayland-0 --width=1280 --height=720 &
WESTON_PID=$!

# Wait for socket
for i in {1..100}; do
    if [ -S "$XDG_RUNTIME_DIR/wayland-0" ]; then
        break
    fi
    sleep 0.1
done

if [ ! -S "$XDG_RUNTIME_DIR/wayland-0" ]; then
    echo "ERROR: Wayland socket not found!"
    kill $WESTON_PID
    exit 1
fi

# Create mock config.ini (default ConfigLocation and TempLocation used by tests)
mkdir -p ~/.config/flex-player /tmp/flex-player-test
cat << 'EOF' > ~/.config/flex-player/config.ini
[Login]
serverList="[{\"connections\":[{\"local\":true,\"uri\":\"https://127.0.0.1:32400\"}],\"enabled\":true,\"name\":\"mockserver\",\"product\":\"Plex Media Server\"}]"
connectionVersion=4
token=mocktoken

[Libraries]
enabledLibraries={}
EOF
cp ~/.config/flex-player/config.ini /tmp/flex-player-test/config.ini

mkdir -p /app/tests/results
: > /app/tests/mock_server_requests.log
python3 /app/tests/mock_server.py 32400 &
MOCK_SERVER_PID=$!
python3 /app/tests/mock_server.py 32401 &
MOCK_SERVER_PID2=$!
python3 - "$MOCK_SERVER_PID" "$MOCK_SERVER_PID2" <<'PY' || { kill $MOCK_SERVER_PID $MOCK_SERVER_PID2 $WESTON_PID 2>/dev/null; exit 1; }
import os, socket, ssl, sys, time
ctx = ssl.create_default_context()
ctx.check_hostname = False
targets = ((32400, int(sys.argv[1])), (32401, int(sys.argv[2])))
for port, pid in targets:
    deadline = time.monotonic() + 10.0
    while True:
        try:
            os.kill(pid, 0)
        except OSError:
            raise SystemExit(f"Mock server process {pid} for port {port} exited prematurely")
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.2) as raw:
                with ctx.wrap_socket(raw, server_hostname="127.0.0.1"):
                    break
        except OSError:
            if time.monotonic() >= deadline:
                raise SystemExit(f"Mock server on port {port} did not become ready")
            time.sleep(0.05)
PY

export PLEX_API_BASE_URL=""

cd /app/build_container

# Run the test(s)
# If no arguments are passed, it runs all tests.
./flex_player_test "$@" > /app/tests/results/qt_output.log 2>&1
RET=$?
cat /app/tests/results/qt_output.log || true
cat /app/tests/mock_server_requests.log || true

# Cleanup
kill $MOCK_SERVER_PID 2>/dev/null
kill $MOCK_SERVER_PID2 2>/dev/null
kill $WESTON_PID
wait $WESTON_PID 2>/dev/null

exit $RET

