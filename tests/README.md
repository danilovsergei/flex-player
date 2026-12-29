# Testing Architecture

Flex Player uses Qt Quick Test (`QTest`) for UI and backend contract tests, native C++ unit tests (`flex_player_cpp_test`), Python mock-server unit tests, and standalone C++ probes for verifying host Wayland/VAAPI hardware playback.

## Test Suites

### 1. Headless Weston Suite

The headless suite runs each Qt Quick Test function inside its own Docker container with a Weston headless compositor so `libmpv` and QML state cannot leak between tests. `tests/docker_entrypoint.sh` starts two instances of the local Python mock server (`tests/mock_server.py`) on loopback HTTPS (`https://127.0.0.1:32400` and `https://127.0.0.1:32401`).

Run everything (`mock-and-scripts`, `cpp-unit`, and `app-headless`):

```bash
./verify_all.sh
```

Or run the headless suite directly after building `flex-player-test`:

```bash
# Build the test image
docker build -t flex-player-test -f Dockerfile.test .

# Default parallelism is 4; override with -j
./tests/run_headless_suite.sh -j 4
```

`tests/run_headless_suite.sh` limits concurrent containers based on live `MemAvailable` (defaults: `MIN_FREE_RAM_MB=6144`, `PER_TEST_RAM_MB=1024`, `--memory=2g` per container).

Run a single test function:

```bash
docker run --rm --memory=2g --pull=never --add-host mock-remote.test:127.0.0.1 flex-player-test DetailsViewsTest::test_49_series_details_view
```

`tests/run_headless_suite.sh` skips `RealConnectionTest` cases because they require a live Plex server on the host network.

### 2. Native C++ Unit Tests

`tests/cpp/tst_plex_cpp.cpp` builds as `flex_player_cpp_test` (when `BUILD_TESTING=ON`, the default) and covers backend C++ behavior without requiring Wayland or Docker:

```bash
cmake -B build
cmake --build build --target flex_player_cpp_test -j "$(./tests/calc_build_jobs.sh)"
ctest --test-dir build -R '^flex_player_cpp_test$' --no-tests=error --output-on-failure
```

CI runs this same target inside `flex-player-test` via `ctest --test-dir /app/build_container -R '^flex_player_cpp_test$' --no-tests=error --output-on-failure`.

### 3. Mock Server & Script Unit Tests

`tests/mock_server_test.py` verifies the local mock Plex server routes, auth checks, SSE broadcast/cleanup, and reset behavior; CI and `./verify_all.sh` also syntax-check the Python modules and shell scripts:

```bash
python3 -m py_compile tests/mock_server.py tests/mock_server_get.py tests/mock_server_state.py tests/mock_server_test.py
python3 -m unittest discover -s tests -p '*_test.py' -v
```

### 4. Physical Hardware Probes

`tests/phys/` contains standalone Wayland/VAAPI/MpvQt probes (`phys_vaapi`, `phys_vaapi_wl_connect`, `phys_hwdec`, `phys_fps`, `phys_qt_render`), plus `tst_real_connection.qml` (`RealConnectionTest`) for testing against a live Plex server. The compiled probes are disabled by default and require an active Wayland session (`WAYLAND_DISPLAY`).

```bash
cmake -B build -DBUILD_PHYS_PROBES=ON
cmake --build build -j "$(./tests/calc_build_jobs.sh)"
./tests/run_phys_suite.sh
```

### 5. UX Screenshot Capture

Capture `1280x720` screenshots of key views and dialogs inside headless Weston Docker:

```bash
./tests/capture_ux_screenshots.sh
```

Pass `--no-build` to reuse the existing `flex-player-test` image, or `--out <dir>` to write somewhere other than `tests/results/screenshots/`.

## Writing Headless Tests

- Use `tryCompare` or `tryVerify` for async state and layout changes rather than fixed sleeps.
- Avoid synthetic system key clicks (such as `Qt.Key_F`) that can destabilize headless Weston; invoke the corresponding QML action directly when testing fullscreen or window state.
- Rely on `tests/mock_server.py` over `https://127.0.0.1:32400` / `:32401` rather than adding mock-only code paths inside production components.

## Remote Connections and `.plex.direct`

`tests/run_headless_suite.sh` passes `--add-host mock-remote.test:127.0.0.1` so tests can exercise DNS-resolved remote hostnames against the local mock server.

When changing connection or URL code in `src/PlexConnectionManager.cpp` or `src/PlexUrlHelper.js`, keep these invariants:

1. Do not assume valid connections must use private LAN ranges (`192.168.x.x`, `10.x.x.x`, `172.16-31.x.x`). Remote connections must survive heartbeats and probes.
2. Bind UI URLs to `PlexConnectionManager` signals/properties (such as `activeUrl`) instead of caching a URL once at startup.
3. Preview or background probes (such as settings previews) must not overwrite or poison the global `PlexConnectionManager` connection state when they fail.
4. Preserve remote `*.plex.direct` URIs as-is so TLS certificate verification continues to match the server hostname on HTTPS connections. Only rewrite local (`conn.local`) `plex.direct` URIs when a direct LAN address is available (see `buildProbeUrl` in `src/PlexConnectionManager.cpp` and `resolveConnectionUrl` in `src/PlexUrlHelper.js`).
