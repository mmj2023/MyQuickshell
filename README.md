# MyQuickshell

A self-contained desktop shell for Wayland compositors (primarily Hyprland), built with [Quickshell](https://quickshell.outfoxxed.me) (requires >= 0.3.1, Qt 6) and styled with a Material 3 theme. Basically the desktop shell where I threw in the whole kitchen sink if I think a feature is cool, I'll probably add it someday.

## Features

- **Top Bar & System Monitor**: Workspaces (with live window previews and ScrollOverview), focused window, clock & calendar overview, weather, CPU/memory/GPU/disk/battery pills, GPU & process overview, system tray, Bluetooth (with codec switching & headphone volume cap), and quick settings.
- **Window Switcher**: `Alt+Tab` live-preview switcher with `Ctrl` latch, workspace/special-workspace grouping, and configurable shortcut.
- **App Launcher**: `Super+Space` launcher for applications, desktop actions, open windows, settings, local files, shell commands (`>`), arithmetic & unit/date/timezone conversions (`=`, `date`, `time`), hashes (`#`), emoji/symbols (`:`), and web/image search (`@`).
- **Notes**: Tabbed plain-text/Markdown editor (`Super+Shift+N`) with optional headless Neovim backend, Ex command prompt, syntax highlighting, multicursors, autosave, and Markdown preview.
- **Desktop & Lock Screen**: Interactive desktop icons, draggable/resizable desktop widgets (analog clock/date, system info, interactive `libghostty-vt` terminal), and a PAM-authenticated lock screen.
- **Screenshots & OCR**: Region/window/screen capture (`Super+Shift+S`) with live annotations, magnifier, result thumbnail, and optional Tesseract OCR.
- **Notifications & Media**: Built-in freedesktop notification center, toast overlay with window focus/open actions, and MPRIS media controls OSD.
- **Wallpapers**: Per-monitor image, video, audio, and 3D model wallpapers with parallax and layering support.
- **Keyboard Navigation**: Built-in Mouseless grid/hint navigation and CursorFocus overlay.

## Showcase

![MyQuickshell desktop bar showcase](assets/MyQuickshell-showcase_full_desktop.webp)

## Running

```sh
cc -o myqs_nob nob.c   # bootstrap the C build driver once
./myqs_nob run         # build helpers and run in foreground
./myqs_nob run-detach  # build helpers and run in background
./myqs_nob stop        # stop running instance
./myqs_nob log         # follow logs and print instance IDs
./myqs_nob lint        # run qmllint on all QML files
./myqs_nob --help      # show all commands and options
```

Running `./myqs_nob` automatically installs bash completions to `~/.local/share/bash-completion/completions/myqs_nob`. You can also generate completions for `bash`, `zsh`, or `fish` with `./myqs_nob completions <shell>`.

## Runtime Dependencies

- **Required**: `quickshell` (>= 0.3.1, Qt 6), a C compiler (`cc`) to bootstrap `./myqs_nob` and build native helpers, and `qmllint` for linting.
- **Optional**:
  - `neovim` + `python3` (`pynvim`) for the Neovim-backed Notes editor.
  - `grim`, `slurp`, `wl-copy`, `tesseract` for screenshots, clipboard copy, and OCR.
  - `mpv` / `ffmpeg` for video wallpapers, `libnotify` / `pipewire` / `wireplumber` for audio & notifications.
  - Qt 6 development headers (`Qt6Quick`, `Qt6DBus`, `Qt6Qml`, `moc`, `pkg-config`) for optional native C++ plugins (notification server, annotation input, terminal).

See `AGENTS.md` for detailed fallback behavior and architecture notes.

## Structure

- `shell.qml` — Root `ShellRoot` entrypoint.
- `Common/` — Theme tokens, icons, and persistent settings.
- `Services/` — Singleton services and compositor/system integrations.
- `Modules/` — Declarative UI modules (`Bar`, `Desktop`, `Launcher`, `Lock`, `Mouseless`, `Screenshot`, `Terminal`, `Wallpaper`, `CursorFocus`).
- `tools/` — Native C/C++/Lua/Haskell helpers and benchmarks.

## License

This project is licensed under the GNU General Public License v3.0 or later (`GPL-3.0-or-later`). See [LICENSE](LICENSE) for details.
