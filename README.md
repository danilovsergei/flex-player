<p align="center">
  <img src="assets/flex_icon.svg" width="128" height="128" alt="Flex Player Icon">
</p>

# Flex Player

Flex Player is a Qt 6 / QML Plex client for Linux built around `libmpv`. It exists because the official Linux Plex clients still rely on XWayland, which breaks HDR output on Wayland desktops.

## Demo

https://github.com/user-attachments/assets/44b2f970-d76e-418d-af6c-999912f4ebb6

## Installation

Flex Player is packaged as a Flatpak bundle. Install the latest release from GitHub with:

```bash
TMP_DIR=$(mktemp -d) && wget -O "$TMP_DIR/flex-player.flatpak" https://github.com/danilovsergei/flex-player/releases/latest/download/flex-player.flatpak && flatpak install --user -y "$TMP_DIR/flex-player.flatpak" && rm -rf "$TMP_DIR"
```

## Screenshots

<p align="center">
  <img src="assets/home_screen.png" width="800" alt="Home Screen">
</p>
<p align="center">
  <img src="assets/series_page.png" width="800" alt="Series Page">
</p>
<p align="center">
  <img src="assets/series_details.png" width="800" alt="Series Details">
</p>

## Why Flex Player

The official Flatpak and Snap Plex clients on Linux run through XWayland, which gets in the way of smooth frame pacing and prevents HDR output. Flex Player runs natively on Wayland and renders video directly through `libmpv` (via `MpvQt`), so you get full `mpv` configuration and Wayland HDR support.

When playback of an HDR movie starts, Flex Player can run a configurable command to turn HDR on for the display and another command to turn it back off when playback ends. The default commands target KDE Plasma on `DP-1` (`kscreen-doctor output.DP-1.hdr.enable output.DP-1.wcg.enable` / `...disable`), so edit them in Settings if your monitor uses a different output name or desktop (such as GNOME). On Flatpak installs, automatic HDR toggling stays disabled until you grant host-spawn permission and restart the app:

```bash
flatpak override --user --talk-name=org.freedesktop.Flatpak io.github.danilovsergei.flex-player
```

## What It Supports

Home shows Continue Watching and Recently Added rails per enabled library. Movies supports Recently Added, Collections, standard and advanced filters (which can be saved as regular or smart collections), watched/unwatched toggles, match/unmatch, and details with year, rating, description, cast, and stream selection. Series groups shows by title with watched/total episode counts, season and episode views, and cast lists.

Music covers artist, album, and playlist browsing, a recommended tab, queue management, and a bottom audio player bar. Search provides both a search-as-you-type popup and a full filtered search page. Video playback includes auto-hiding controls, audio/subtitle track selection, `mpv`-style seeking, progress reporting to Plex, and screensaver inhibition.

Sign-in supports Plex account (PIN) auth or a manual API token across multiple servers (including friends' shared libraries), with automatic switching between local LAN and remote HTTPS connections, selectable Movies/Series/Music libraries, and configurable hotkeys.

Settings are stored in:

- Flatpak: `~/.var/app/io.github.danilovsergei.flex-player/config/flex-player/config.ini`
- Source build: `~/.config/flex-player/config.ini`

## MPV Configuration

Flex Player loads custom `mpv` configuration and scripts from the same config directory (`.../flex-player/mpv/mpv.conf` and `.../flex-player/mpv/scripts/`):

- Flatpak: `~/.var/app/io.github.danilovsergei.flex-player/config/flex-player/mpv/`
- Source build: `~/.config/flex-player/mpv/`

## Limitations

- Targets Linux with Wayland; it is not tested on X11, macOS, or Windows.
- Not yet published on Flathub, so releases are installed from the `.flatpak` bundle attached to GitHub Releases.
- Automatic HDR toggling defaults to KDE Plasma's `kscreen-doctor` on `DP-1` with WCG enabled, and in Flatpak it requires the `org.freedesktop.Flatpak` override shown above.
- Hardware decoding relies on the host driver stack (for example VAAPI) matching the Flatpak or local `libmpv`/`ffmpeg` build.

## Development

See [BUILD.md](BUILD.md) for source builds, CMake presets, and Flatpak packaging instructions. See [tests/README.md](tests/README.md) for the headless Weston UI test suite and hardware probes.
