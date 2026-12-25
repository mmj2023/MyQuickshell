# MyQuickshell

A self-contained desktop shell for Wayland compositors (primarily Hyprland), built with [Quickshell](https://quickshell.outfoxxed.me) (requires >= 0.3.1, Qt 6) and styled with a Material 3 theme.

## Features

- **Top Bar**: Workspaces, focused window, clock & calendar overview, weather, system stats (CPU, memory, GPU, disk, battery), system tray, media controls, notifications, and quick settings.
- **App Launcher**: Search installed applications, desktop actions, open Hyprland windows, shell settings, and command-line actions (`Super+Space`).
- **Notes**: Tabbed plain-text/Markdown editor with optional headless Neovim backend (`Super+Shift+N`), syntax highlighting, and Markdown preview.
- **Desktop & Lock Screen**: Interactive desktop icons, desktop widgets (clock, system info, interactive terminal), and a PAM-authenticated lock screen.
- **Screenshots & OCR**: Region/window/screen capture with live annotations, magnifier, and optional Tesseract OCR.
- **Notifications & Media**: Built-in freedesktop notification center, toast overlay, and MPRIS media controls OSD.
- **Wallpapers**: Per-monitor image, video, and 3D model wallpapers with parallax and layering support.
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
