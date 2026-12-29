# Build and Install Instructions

## Requirements

- **C++17 compiler** (GCC or Clang)
- **CMake** 3.16 or newer
- **Extra CMake Modules (ECM)** 6.15.0 or newer (required by `3rdparty/mpvqt/CMakeLists.txt`)
- **pkg-config**
- **Qt 6** modules: `Gui`, `Quick`, `Network`, `OpenGL`, `DBus` (plus `Test`, `QuickTest` when `BUILD_TESTING=ON`, and `Svg` at runtime for SVG icons)
- **libmpv** development headers and library
- **MpvQt** (vendored as a git submodule at `3rdparty/mpvqt`)

If you also want to build the optional physical hardware probes in `tests/phys/`, you need `libva` (`va`, `va-drm`, `va-wayland`) and `wayland-client`.

## Building from Source

1. Clone with submodules:
   ```bash
   git clone --recurse-submodules https://github.com/danilovsergei/flex-player.git
   cd flex-player
   ```

2. Configure and build using the `default` preset (writes `build/compile_commands.json` for tooling like `clang-tidy`):
   ```bash
   cmake --preset default
   BUILD_JOBS="$(./tests/calc_build_jobs.sh)"
   cmake --build --preset default -j "$BUILD_JOBS"
   ```
   `tests/calc_build_jobs.sh` caps parallelism using live `MemAvailable` (defaults: 8 GB reserved, 2 GB per job, max 12 jobs) so cold builds do not exhaust memory on high-core-count machines.

   With `BUILD_TESTING=ON` (the default), this builds three executables in `build/`:
   - `flex_player_app`: main application
   - `flex_player_test`: Qt Quick Test runner
   - `flex_player_cpp_test`: native C++ unit test runner (`ctest --test-dir build -R '^flex_player_cpp_test$' --output-on-failure`)

   Pass `-DBUILD_TESTING=OFF` (as the Flatpak manifest does) to build only `flex_player_app` without `Qt6::Test` / `Qt6::QuickTest`.

### Debug / ASan / UBSan Build

A second preset enables Debug symbols, `-Wall -Wextra`, AddressSanitizer, and UndefinedBehaviorSanitizer into `build-asan/`:

```bash
cmake --preset asan-ubsan
BUILD_JOBS="$(./tests/calc_build_jobs.sh)"
cmake --build --preset asan-ubsan -j "$BUILD_JOBS"
```

### Optional Physical Hardware Probes

Hardware probes under `tests/phys/` are disabled by default. To build them into `build/tests/phys/`:

```bash
cmake -B build -DBUILD_PHYS_PROBES=ON
cmake --build build -j "$(./tests/calc_build_jobs.sh)"
```

## Running the App

```bash
./build/flex_player_app
```

Flex Player configures `mpv` for native Wayland rendering with `hwdec=auto-safe`. Make sure the matching GPU drivers (for example VAAPI) are installed on the host.

## Verification

Run all configured delivery suites (`mock-and-scripts`, `cpp-unit`, and `app-headless` — Python/shell checks, native C++ unit tests, host build, Docker test image rebuild, and headless Weston UI tests):

```bash
./verify_all.sh
```

See [tests/README.md](tests/README.md) for running individual tests and capturing UX screenshots.

## Building the Flatpak

The Flatpak manifest is [io.github.danilovsergei.flex-player.json](io.github.danilovsergei.flex-player.json). It currently targets `org.kde.Platform//6.11` and `org.kde.Sdk//6.11`, and builds `luajit`, `ffmpeg`, `libass`, `libplacebo`, `libmpv` (v0.41.0), and `flex-player` (which applies `flatpak/patches/mpvqt-flatpak-fixes.patch` to the vendored `3rdparty/mpvqt` submodule).

Note: `.github/workflows/release.yml` currently runs inside the `ghcr.io/flathub-infra/flatpak-github-actions:kde-6.8` container image; the GitHub Action configures Flathub and `flatpak-builder` pulls the `6.11` runtime declared in the manifest.

To build the bundle locally using that same container:

1. Start the container from the repo root (`--privileged` is needed for `flatpak-builder` bubblewrap sandboxes):
   ```bash
   docker run --rm -it \
     --privileged \
     -v "$(pwd):/workspace" \
     -w /workspace \
     ghcr.io/flathub-infra/flatpak-github-actions:kde-6.8 \
     bash
   ```

2. Inside the container, create `/etc/machine-id`, ensure Flathub is configured if `6.11` is not pre-cached, build, and export the bundle:
   ```bash
   dbus-uuidgen > /etc/machine-id
   flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
   flatpak-builder build-dir io.github.danilovsergei.flex-player.json --install-deps-from=flathub --force-clean --disable-rofiles-fuse --repo=repo
   flatpak build-bundle repo flex-player.flatpak io.github.danilovsergei.flex-player
   exit
   ```

3. Install and run on the host:
   ```bash
   flatpak install --user -y flex-player.flatpak
   flatpak run io.github.danilovsergei.flex-player
   ```

If you have `flatpak-builder` installed on the host with the `org.kde.Platform//6.11` and `org.kde.Sdk//6.11` runtimes, you can run the `flatpak-builder` and `flatpak build-bundle` commands directly without Docker.
