# Project Context

- **Repository:** `flex-player` (Qt 6 / QML / C++17 Plex client using libmpv)
- **Default branch:** `main`
- **Submodules:** `3rdparty/mpvqt`
- **Structure:**
  - `CMakeLists.txt`: compiles `flex_player_app`, `flex_player_test`, and `flex_player_cpp_test`
  - `src/`: C++ backend and QML views
  - `assets/`: Monochrome SVG icons and app icon
  - `tests/`: Headless Weston QtQuickTest UI suite (`tst_*.qml`), `mock_server.py`, and physical-network/hardware tests under `tests/phys/`
  - `flatpak/patches/` and `io.github.danilovsergei.flex-player.json`: Flatpak packaging manifest and patches

## Delivery & Verification

- **Single source of truth:** `.agents/delivery.json` drives the global Antigravity hook (`~/.gemini/config/hooks/delivery_guard.py`), `verify_all.sh`, `.githooks/pre-commit`, and `.githooks/pre-push`.
- Always create a dedicated branch off `main` before editing code (`/feature` / `/ship`).
- Run full verification locally with `./verify_all.sh` (or `./verify_all.sh --suite app-headless`), which builds `./build`, rebuilds the `flex-player-test` Docker image, and runs `./tests/run_headless_suite.sh -j "$(nproc)"`.
- Physical `RealConnectionTest` cases are skipped in headless CI and require a live Plex server on host networking.
- Avoid hardcoded `/home/<user>` paths; rely on `PATH` and `nproc`.
- One-time setup after cloning: `git config core.hooksPath .githooks`.

## UX Review & Screenshots

- Capture rendered `1280x720` screenshots of key views/dialogs/states inside headless Weston Docker with `./tests/capture_ux_screenshots.sh` (pass `--no-build` to reuse the existing `flex-player-test` image, or `--out <dir>` to override the output path).
- Screenshots are written to gitignored `tests/results/screenshots/` via `tests/ux_capture/tst_ux_screenshots.qml` (also smoke-tested during `./verify_all.sh` using an ephemeral fallback path inside the container).

## Artifact Rebuilds

- Local Flatpak bundle (`flex-player.flatpak`) is intentionally excluded from `artifact_checks` so edits are not blocked on Flatpak rebuilds.
- Rebuild and install locally when ready for visual inspection:
  `flatpak-builder build-dir io.github.danilovsergei.flex-player.json --force-clean --disable-rofiles-fuse --repo=repo && flatpak build-bundle repo flex-player.flatpak io.github.danilovsergei.flex-player && flatpak install --user -y flex-player.flatpak` (or `./install_flatpak_locally.sh` if present locally).
