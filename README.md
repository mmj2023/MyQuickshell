# MyQuickshell

A self-contained Quickshell desktop shell for Wayland compositors. It renders a
top bar (clock, workspaces, system tray) with a Material 3 theme, built on top
of [Quickshell](https://quickshell.outfoxxed.me) (requires >= 0.3.1, Qt 6).

This is a starting point: a single top bar, structured so that more modules
(control center, dock, notifications, lock, ...) can be added following the
same conventions. The bar includes a Notes button that opens a file-based
plain-text editor with tabs, Open/Save/New actions, optional line numbers,
configurable autosave, and a Markdown preview that renders note contents without
changing the saved Markdown source. File dialogs default to
`~/Documents/notes/`. When the optional Neovim backend is available, Neovim
owns the active buffer and editor state; QML document/session data mirrors
accepted backend snapshots for persistence, and the overlay displays that
state in the themed QML editor surface. The editable Qt Quick text editor is
used only when the optional backend is unavailable. The command-line prompt is
rendered by QML and forwards Ex commands to headless Neovim; Neovim's own
terminal UI is not embedded or rendered. Each Notes document maps to a Neovim
buffer: the QML document tabs select those buffers, and Neovim buffer navigation
(such as `:bnext` and `:bprevious`) also selects the matching Notes tab. These are
buffers rather than Neovim tabpages, which represent window layouts. Editor
keys and completed Ex commands are passed to Neovim for processing rather than
reimplementing Vim motions in QML. The QML command prompt is a visible input
surface because headless Neovim does not render its own command line. The
prompt forwards command-line keystrokes to Neovim, preserving its built-in
completion, editing keys, and command history; completion candidates appear in
a themed menu in the Notes overlay. Neovim's `showcmd` messages display pending
key sequences in the Notes status bar. Vim macros are handled by Neovim; while a
macro is recording, the status bar displays its register. The
Notes-specific `:w` and `:q` actions are handled through NotesService to save
or close the current note buffer; `:q` does not close the overlay. Character,
line, and block Visual selections are rendered in the QML editor, along with
Neovim 0.13+ native multicursors when available. Use Neovim's `Q` or `zq` to
add cursors and `Ctrl-L` to clear them. The editor uses Neovim's detected
filetype and syntax groups to color text with the current shell theme; unnamed
notes default to Markdown highlighting. Notes up to 2,000 lines are highlighted
as a whole; larger documents are highlighted in 200-line chunks around the
visible editor area, with a bounded cache for recently viewed chunks. Search and
substitution matches use Neovim's regex and `hlsearch`, `incsearch`, and
`inccommand` options; the editor also reflects Neovim's `number`,
`relativenumber`, `wrap`, `cursorline`, and `tabstop` settings. `:set` and Lua
option changes are reflected in the Notes view. Search highlights are transient
by default; enable persistent matches with `:set hlsearch` or
`:lua vim.opt.hlsearch = true`. Line numbers default to both absolute and
relative (`:set nu relativenumber`).

The built-in launcher opens from the bar button or Super+Space. It searches
installed applications and desktop actions, open Hyprland windows, shell
settings, recent selections, and configurable menu actions in separate
Applications, Desktop settings, Windows, and Command line sections. Each section
can scroll through all of its matches; sections appear side by side, the best
match is selected, Ctrl+Left/Right
switches sections, and Ctrl+Tab switches between a section's results and its
subsections (such as Desktop actions). Subsections have their own scrollable
lists and keep several actions visible beneath the application results.
History results and history-based ghost completions are disabled by default.
Enable the History section in Quick Settings to show them; its privacy mode
shows the highest-ranked 2–3 matches only when a typed query has exactly 2–3
history matches, with the best prefix completion kept as ghost text. History
results and ghost completions are blurred by default, with a separate blur
toggle. Reopening offers
the last query as ghost text only when history is enabled and its current
display mode permits it, without inserting it or changing Neovim mode.
Ctrl+Up/Down cycles command history. Prefix
queries with `>` to run a shell command, `=` for arithmetic, `@` for a web
search, `/` for files throughout the home directory, or `?` to search settings.
Automatic local file results in regular searches are optional and can be
enabled in Quick Settings; `/query` remains available when the option is off.
File search indexes regular files throughout the home directory, without a
depth limit; unreadable directories are skipped. The index is cached locally,
refreshed after 24 hours on the next search, and can be rebuilt from Quick
Settings.
Use `= 10 km to mi` for unit conversion, `date <timestamp-or-date> [in Zone]`
for date/epoch conversion, and `time Zone` or
`time 09:00 UTC to Asia/Tokyo` for time-zone lookup/conversion. Prefix text
with `#` to generate a SHA-256 hash (`#sha1`, `#sha512`, and `#md5` are also
supported), or `:` to search emoji and symbols; selecting a conversion, hash,
emoji, or symbol copies it to the clipboard.
Typing `@query` fetches web results into the launcher. SearXNG is the default
provider (`http://127.0.0.1:6060`); change the provider or SearXNG base URL in
Quick Settings. SearXNG also supplies a separate image-results section;
results show site favicons and image previews, with per-image Copy/Save buttons
and Ctrl+C/Ctrl+S actions for the selected image. DuckDuckGo is also available
as an external provider, but may require
human verification. Search queries go to the selected provider; site icons
are fetched from DuckDuckGo's favicon service by hostname, and image previews
and downloads come from the image URLs returned by SearXNG. SearXNG must have
JSON search output enabled. The optional AI web overview is disabled by default
and can be enabled in Quick Settings; it adds linked citations, image
references, and follow-up chat through OpenCode using OpenRouter. Connect
OpenRouter in OpenCode (`/connect`); launcher calls use OpenCode's standalone
mode to avoid waiting on an interactive background session. The launcher
starts with the free `openrouter/z-ai/glm-5.3:free` model. Web results load
independently and are not held up by AI requests; each model attempt times out
after 45 seconds. Search queries and result snippets are sent to OpenRouter.
If a free model times out or reports a quota/rate limit, the launcher tries up
to three other free OpenRouter models available through `opencode models`; if
none work, regular web results remain available.
Recognized shell commands can also be run directly without `>`; unmatched
searches fall back to a web search. Command mode suggests executables found on
`PATH` and completes matching argument paths with Tab; directory completions
retain a trailing slash so they can be explored further. Recent commands and
selections are persisted in
`$XDG_CONFIG_HOME/myquickshell/launcher-history.json` (default:
`~/.config/myquickshell/launcher-history.json`). Boolean settings can be
toggled from results, while other settings open Quick Settings. Additional
menu entries can be supplied in
`$XDG_CONFIG_HOME/myquickshell/launcher.jsonc` (default:
`~/.config/myquickshell/launcher.jsonc`).

Desktop widgets can be managed from the desktop right-click menu or Quick
Settings → Desktop Widgets. The widget editor supports dragging, resizing,
hiding, removing, and adding widgets; it shows live pixel position and size, and
right-clicking an individual widget while editing opens its own action menu.
Layouts are saved in MyQuickshell settings and shared across displays. Widgets
are click-through by default so they do not block other desktop widgets; toggle
input from the editor when a widget needs pointer or keyboard interaction. The
included analog clock/date and system-info widgets are enabled by default.
System info runs the per-widget command configured in Quick Settings and
displays its standard output and any errors, including ANSI terminal colors.
Commands run inside a pseudo-terminal so color-aware programs emit their normal
terminal output. The default is `fastfetch`; fastfetch is optional, and the
command can be changed to any installed command or shell pipeline. Each system
info widget has its own refresh interval and maximum run count in Quick
Settings; it runs once immediately and then at the configured interval, and a
maximum of `0` means unlimited runs. This is a captured-output terminal view,
not an interactive terminal emulator.

> Requires a compositor with the wlr-layer-shell protocol (Hyprland, river,
> sway, and friends all support it). Workspace state is read via `hyprctl`; the
> bar degrades gracefully on other compositors, simply hiding that widget.
> On Hyprland, right-click an inactive workspace to view live previews of its
> open windows using Quickshell's native Wayland screencopy support.
> Alt+Tab selects the next current-workspace window; releasing Alt commits the
> selection. If Alt is still held after 150 ms, the live-preview switcher
> appears, even if Tab has been released. Ctrl latches the overlay open; a
> release of the Alt used to open it keeps it open. Re-pressing and releasing
> Alt, Esc, or clicking commits the selected window and closes the overlay.
> While latched, Tab/Shift+Tab advances the preview selection without closing
> the overlay. The pinned switcher shows open special workspaces as group
> options; Enter opens a group's apps, Tab cycles them, and Esc returns to the
> group list. Pressing and releasing Alt again while a group option is selected
> opens that group and keeps the overlay open. A second Esc closes/cancels or
> commits an app selection. If the switcher starts on a visible special
> workspace, its apps are included; the underlying regular workspace's apps
> are listed individually when there are one or two, or as a workspace group
> when there are more.
> Use Alt+Shift+Tab or Alt+grave to cycle backward. On startup, MyQuickshell
> replaces Hyprshell's matching Alt+Tab bindings so the switchers do not compete.
> Right-clicking the workspace pill outside its numbered buttons opens the
> optional ScrollOverview live workspace overview.
> When CPU and memory widgets are both enabled, click each metric in the
> combined pill to expand its reading; right-click either metric to open the
> corresponding live System Monitor tab. Click a GPU reading to open the GPU
> overview. GPU cards are stacked in a scrollable list and expose available
> utilization, VRAM, memory-controller, temperature, power, and device identity
> details. Processor and memory tabs also summarize GPUs with measurable
> activity. The overview also includes a searchable, sortable process list
> with user/system and per-GPU filters and per-process
> signal controls; terminating signals require confirmation and signaling is
> limited to processes owned by the current user.
> Detected DRM graphics devices are listed in the pill and GPU overview; live
> utilization and per-process attribution depend on metrics exposed by each
> device's driver.

## Runtime dependencies

- **Required:** Quickshell 0.3.2 or newer with Qt 6 (including the
  `quickshell` and `qs` command-line tools), and a Wayland compositor
  supporting `wlr-layer-shell`.
- **Optional terminal integration test (development only):**
  `./myqs_nob test-ghostty-vt` uses the repository's Nob build driver to build
  a QML extension against the pinned upstream `libghostty-vt` 1.0.0 release
  and runs a headless integration smoke test. It requires Zig 0.17.x, a C++
  compiler, Qt 6 Core/QML/Quick/Network development files, `pkg-config`,
  `curl`, `tar`, and `sha256sum`; the first run fetches checksum-verified
  source and dependency archives. This test does not change the shell runtime;
  it verifies QML plugin loading, VT parsing, formatted screen snapshots,
  rendered Qt Quick output, keyboard encoding, geometry-driven resizing, and a
  test-owned PTY input/output round trip, including terminal query replies. It
  also starts the Python session runtime and attaches the QML terminal item to a
  real PTY session, checking replayed output, terminal query replies, keyboard
  input, and resize across the Unix-socket protocol. The successful build
  promotes the native item to `Modules/Terminal`. The Fastfetch desktop widget
  can switch between this live libghostty session renderer and its captured
  ANSI fallback through Desktop Widget settings. Interactive mode keeps a shell
  alive after the initial command, accepts keyboard input and mouse focus, and
  supports native viewport scrolling with the mouse wheel. It loads the existing
  Kitty/Ghostty terminal palette and exposes configurable terminal transparency.
  Interactive widgets use a top Fastfetch pane and a bottom configured
  login-shell pane; Ctrl+H/J/K/L moves focus by default, and the bindings are
  configurable under Settings.
  The pane layout and directional adjacency come from a workspace model owned
  by the terminal runtime; the widget only renders and attaches to its pane
  sessions. The shell uses the configured interactive login shell, loads the
  user's normal startup files, and uses the normal Bash history file.
  It also checks
  Kitty keyboard-mode encoding and static Kitty graphics placement from raw
  RGBA, zlib-compressed RGB, and PNG-formatted data, plus two-frame animation
  playback scheduled through libghostty-vt's animation API. The PNG check
  installs a Qt-based decoder through libghostty-vt's host callback; it is
  test-only. A separate C-ABI probe exercises OSC 52 and Kitty clipboard
  read/write callbacks with synthetic contents; the QML item does not connect
  these callbacks to a real desktop clipboard or provide consent UI. Parsed
  OSC 8 hyperlinks are not exposed as interactive links. The QML item itself
  does not own PTYs or processes; persistent session management remains a
  separate service/runtime task. `TerminalSessionService` ensures the optional
  runtime daemon is available and supplies its socket path to shell clients.
  `./myqs_nob stop` sends the runtime shutdown IPC before stopping Quickshell.
- **Terminal session runtime prototype (optional):** Python 3 runs
  `Services/TerminalSessionRuntime.py` with only standard-library modules.
  Start it in a separate terminal with
  `python3 Services/TerminalSessionRuntime.py serve`; use `list`,
  `list-workspaces`, `new`, `workspace-create`, `close`, and `stop` subcommands
  to inspect and manage sessions (`close` and `stop` terminate the associated
  processes). The runtime owns workspace split ratios, pane/session identities,
  and directional adjacency; GUI clients consume that model rather than
  defining their own pane graph. Runtime PTY children reset Python's ignored
  `SIGPIPE` disposition and strip inherited Kitty/tmux/WezTerm identity so
  shell profile hooks behave as they do in a real terminal. The default local
  socket is under
  `$XDG_RUNTIME_DIR/myquickshell/` (or the user cache directory when
  `XDG_RUNTIME_DIR` is unset), and is restricted to the current user. The
  runtime owns PTYs independently of Quickshell, so sessions survive shell
  reloads while the runtime remains running. `./myqs_nob test-terminal-runtime`
  exercises PTY creation, output replay, controller/read-only attach modes,
  input, resize, replay limits, and the TUI attach/detach path. This is an early
  protocol/runtime/TUI prototype. The QML shell starts/owns it through
  `TerminalSessionService` and the desktop terminal pane attaches through
  `Modules/Terminal`. Output
  replay is stored in private temporary files, limited to 256 MiB per session
  by default, and removed when the runtime exits; attaching is refused if the
  history limit is exceeded. Runtime exit or system reboot does not preserve
  arbitrary child processes. An initial TUI client is available with
  `python3 Services/TerminalSessionTui.py`: use `j`/`k` and Enter to choose a
  controlling attachment, `v` for a read-only attachment, `n` to create a
  command session, `r` to refresh, `x` then `y` to confirm closing a session,
  and Ctrl+] to detach without terminating it. Runtime-owned workspaces and
  their panes are listed first; selecting a pane attaches to its existing
  session, while ungrouped sessions remain available below. The TUI sends
  session output directly to the host terminal, which supplies rendering and
  protocol support; it still has no independent screen model or scrollback
  navigation. A control attachment owns input and terminal resize until detach;
  read-only attachments may coexist with that controller.
- **Optional:** `fastfetch` is the default command for the system-info desktop
  widget. If it is unavailable, the widget displays the command error; users
  can set another installed command in Quick Settings → Desktop Widgets.
  `script` from util-linux supplies the pseudo-terminal used by that widget.
  Without it, system-info commands cannot run and the widget displays the
  command error; other shell features are unaffected.
- **Keyboard mouse overlay (optional):** Press `Super+Ctrl+X` to open the
  Mouseless-style grid on the monitor under the pointer. Select a 6x5 cell,
  press `Space` to refine into a 4x4 grid, select a subcell and press `Space`
  again to refine once more, then select a final 4x4 cell to click. `Enter`
  clicks the center of the selected area; `M` selects a move action,
  `Shift` right-clicks, and holding `Alt` while choosing a final cell starts a
  drag. `Backspace` returns to the previous grid. `Tab` toggles grid and free
  mode (`HJKL` or arrow keys move in Vim directions; `Space`, `R`, and `E` hold the
  left, right, and middle buttons; `M`, `,`, `.`, and `/` scroll). `Escape`
  closes the overlay, and Page Up/Page Down switches monitors. The overlay
  dynamically checks for shortcut conflicts and reports its status in the
  Settings Diagnostics section. It requires the optional native input helper
  built by `./myqs_nob build`, the `dotool` runtime utility, and write access to
  `/dev/uinput`; without them it does not open and Diagnostics reports the
  reason. Mouseless' accessibility-label mode is not included because it is
  documented as unsupported on Hyprland.
- **Launcher:** The built-in launcher searches installed applications and
  desktop actions, Hyprland windows, shell settings, history, and JSONC menu
  entries. Use `>` for shell commands, `=` for arithmetic, `@` for web search,
  `/` for file search, and `?` for settings. Optional local file results can
  be enabled in Quick Settings; regular searches then include matching files
  from anywhere under the home directory. The first file query builds a full
  regular-file index (unreadable directories are skipped); the index is cached
  locally, refreshed after 24 hours on the next search, and can be rebuilt in
  Quick Settings. Command history and selections are stored in the
  user's MyQuickshell config directory; command-name suggestions are built
  from executables on `PATH`; Bash's `compgen` supplies command argument/path
  completions. Without Bash, argument/path completion is unavailable, while
  executable suggestions, history, and command execution remain usable.
  `find` supports file search and command suggestions; `curl` fetches web/image
  results from the selected provider,
  and `xdg-open` opens web and file results. SearXNG is the default local
  provider. Optional OpenCode CLI access with an authenticated OpenRouter
  account enables AI overviews and follow-up chat when the Quick Settings
  toggle is on. The launcher sends search queries and result snippets to
  OpenRouter, starts with `openrouter/z-ai/glm-5.3:free`, and retries model
  timeouts and quota/rate-limit errors with up to three other free OpenRouter
  models available through `opencode models`. It resolves OpenCode from `PATH`
  or common NVM install locations; regular search remains usable if OpenCode
  or OpenRouter is unavailable;
  GNU `date`, `env`, and the `sha*sum` utilities from coreutils power the
  optional date/time and text-hash runners; those runners report an error if
  unavailable.
  DuckDuckGo is an optional external alternative. Optional `wl-copy` enables
  copying selected image results; saving remains available without it. If
  `curl` is unavailable, in-launcher web results and image transfer are
  unavailable, but browser search remains usable. Add menu actions in
  `$XDG_CONFIG_HOME/myquickshell/launcher.jsonc` (default:
  `~/.config/myquickshell/launcher.jsonc`).
  Automatic Super+Space binding is enabled by default and can be disabled in
  Quick Settings. On Hyprland it temporarily replaces a statically declared
  Lua `hl.bind(..., hl.dsp.exec_cmd(...))` binding and restores that binding
  when disabled or when `./myqs_nob stop` is used. The stop command requests
  launcher cleanup before stopping Quickshell. If the existing binding cannot
  be safely reconstructed, automatic takeover is refused; Quick Settings shows
  a manual bind example instead.
- **Lock screen:** Open it from Quick settings → Lock. It uses Quickshell's
  Wayland session-lock protocol and PAM's `login` service; successful PAM
  authentication is required to unlock. The clock/date, media controls, and
  notification count are shown over a blur of the pre-lock desktop contents,
  without requiring a wallpaper file. Connected
  accessory battery levels are shown with device-type icons; names are
  configurable in Quick settings and blurred until hovered. The media and
  notification options are also configurable there. Quick settings can choose
  the captured desktop, the global wallpaper stack, the current workspace's
  wallpaper stack, or an opaque themed background as the source; the blur
  setting is independent of that choice. The lock-screen keyboard
  can be toggled from the password field and provides a tenkeyless desktop
  layout with function, navigation, and arrow keys, plus Shift and Caps Lock.
  Before requesting the session lock, the shell captures each display from the
  selected source and keeps the frame in memory. Screen capture uses
  Quickshell's native screencopy API; wallpaper sources render the selected
  stack without desktop overlays or audio playback. Content-safe background
  blur is enabled by default in Quick settings → Lock screen; it downsamples
  the captured frame before applying a stronger blur to conceal window
  contents.   Blur is a separate layer over wallpaper sources; disabling it reveals those
  wallpapers unblurred. Screen captures stay opaque when blur is disabled to
  avoid exposing window contents; choosing the Opaque background source always
  uses a solid themed surface. Double-click the lock-screen background to
  toggle blur. If a display cannot be captured, its lock surface falls back to
  an opaque themed background; the session still locks.
  Run `./myqs_nob --debug lock-preview` to toggle a visual preview on every display;
  it does not lock the session. The preview takes keyboard focus so Escape
  closes it; other typed keys do not reach apps underneath. Pointer input
  passes through, and compositor shortcuts such as screenshot capture remain
  available. A Close preview control and the toggle command also dismiss it.
  Pointer passthrough requires the optional native input helper. If it is
  unavailable, the preview refuses to open rather than blocking desktop input.
  Right-click the launcher for a power menu with lock, log out, suspend,
  restart, and power-off actions. Suspend/restart/power-off use optional
  `systemctl`; logout uses `loginctl` for the current session, and failures are
  shown in the menu.
  Suspend, restart, and power-off controls use optional `systemctl`; if
  unavailable, the failed action is reported on the lock screen.
  The Hyprland lock bind waits for MyQuickshell's secure-state confirmation,
  then checks for a running DMS process before trying DMS, and finally tries
  Hyprlock. Its bounded IPC checks use `timeout`; DMS detection uses `pidof`.
  If Hyprlock is missing or fails, the helper requests a final systemd
  `loginctl lock-session`.
- **System statistics and GPU telemetry:** Bash runs the telemetry probes. The
  CPU and memory probe prefers its compiled C helper and falls back to the
  shell/awk collector. The DRM fdinfo scanner prefers its compiled C helper;
  if unavailable or failing, it falls back to shell/awk, then the optional
  compiled Haskell implementation. Build the C helpers with a C compiler and
  `./myqs_nob build`; GHC is optional and only needed to build the final GPU fallback.
  The shell/awk fallbacks require `awk`, and the GPU fallback also requires
  `find`. `nvidia-smi` is optional and supplies additional NVIDIA telemetry;
  without it, DRM/sysfs metrics remain available where exposed by the driver.
  A direct launch prompts to build the C helpers if either is missing; declining
  keeps the shell/awk fallbacks active for that session. GPU metrics remain
  limited to data exposed by each driver.
- **Build and validation tools:** A C compiler (`cc`) is required to bootstrap
  `myqs_nob` and build the primary CPU/memory and GPU helpers. `qmllint` is required
  for `./myqs_nob lint`. GHC is optional for normal builds; without it, the Haskell
  GPU fallback is not built. Qt 6 Quick/QML development files, Qt 6 `moc`, and
  `pkg-config` are optional and build the native input helper used for
  lock-preview and live-overlay pointer passthrough; without them, the lock
  preview refuses to open and screenshots/live drawing still work, but clicks
  cannot pass through the live annotation overlay. The helper also uses Qt 6
  Wayland client development files and `wayland-client` headers for the
  compositor-confirmed frame barrier used by live annotation zoom snapshots.
  If a compositor surface callback cannot be requested at runtime, zoom falls
  back to a Qt rendered-frame barrier. Without the optional native helper build
  dependencies, the rest of the shell still works, but live annotation zoom
  reports that clean capture is unavailable.
- **Hyprland integration:** `hyprctl` is used for workspace state and related
  compositor actions; those widgets are unavailable outside Hyprland. The
  Alt+Tab switcher uses Hyprland's dynamic Lua binding API and Quickshell's
  native Wayland screencopy support. Applying wallpaper, screenshot, or
  Alt+Tab shortcuts checks active binds and scans Lua config files under the
  XDG config directory with `find`. If `find` or the config is unavailable, or
  a conflict cannot be verified, the new shortcut is not installed; previously
  saved shortcuts are restored directly on startup.
- **Notification focus fallback (optional):** `tmux` enables the notification
  center's configurable fallback for notifications that do not identify an
  open window. The optional C++ notification-server plugin in
  `tools/notification-server/` resolves the sender PID from the standard
  freedesktop notification request and exposes it to QML. `./myqs_nob` builds and
  loads the plugin when Qt 6 QML, GUI, and D-Bus development files are
  installed; if the plugin cannot load or claim the notification service,
  MyQuickshell falls back to Quickshell's native `NotificationServer`. Without
  the plugin, focus uses the active attached tmux pane captured when the
  notification arrived.
  The owned server implements the freedesktop Notifications 1.3 D-Bus
  interface, including actions, markup, hyperlinks, images, sound hints, and
  persistence; inline replies are exposed as a MyQuickshell extension. The
  notification protocol has no standard video payload.
  When sender ancestry cannot be matched to a pane, the same conservative
  fallback is used. Without `tmux`, process ancestry (`ps`), or an attached
  client that maps to a Hyprland window, the fallback does not guess. Direct
  notification-to-window matching remains available. The shell's own `qs ipc`
  control remains Unix-socket based.
  `qs ipc call notification-focus focusLatest` requests the same focus
  resolution for the most recently received notification.
- **Hardware media and brightness keys:** On Hyprland, MyQuickshell checks
  existing runtime and Lua-config bindings before installing its configurable
  volume, output/microphone mute, monitor and keyboard backlight, and MPRIS
  playback shortcuts. Existing matching bindings are left untouched. When
  DMS is running, its default media and monitor-brightness bindings are used
  instead. OSDs observe PipeWire volume/mute and MPRIS playback state directly,
  and observe backlight changes through udev, regardless of whether changes
  come from MyQuickshell, DMS, `wpctl`, a media player, or another controller.
  MyQuickshell fallback bindings are temporary and require the shell to be
  running; DMS or system-configured bindings continue to work without it.
  Shortcuts and their status are shown in Settings > Diagnostics. Quick Settings
  has independent volume, microphone, screen-brightness, keyboard-backlight,
  and media-playback OSD toggles, plus a master display toggle. Media-playback
  tracking is off by default.
  `brightnessctl` is optional and is used by the brightness controls when
  available; without a controllable backlight device, the other media controls
  continue to work and brightness actions report that they are unavailable.
  `udevadm` (from systemd) is optional and enables brightness OSD updates for
  external backlight changes; without it, brightness OSDs still update after
  MyQuickshell's own brightness actions.
- **Screenshot tool:** On Hyprland, `Super+Shift+S` opens a layer-shell
  selector using Quickshell's Wayland screencopy support. The bar's Screenshot
  button starts capture on left click and opens its settings on right click.
  Choose region or full-display capture, with an optional 3-, 5-, or 10-second
  delay. Region selection can be moved or resized with handles and nudged with
  the arrow keys; the last region is remembered per display. The annotation
  editor supports freehand, arrows, lines, a unified shape tool for boxes,
  ovals, and configurable-sided polygons, marker, and editable text. Shapes can
  be outlined, highlighted, or solid. It also supports object
  selection/movement/deletion, plus an Erase tool that deletes touched items,
  removes portions of annotations, or punches transparent holes in the
  captured pixels. Adjustable stroke width, undo, redo, a pointer-following
  magnifier, and themed ink colors are also available. Selected objects
  can be moved with the arrow keys and removed with Delete; Ctrl+Z/Ctrl+Y
  undo/redo. Save writes lossless WebP by default, with PNG and AVIF (AV1) also
  selectable, under the XDG Pictures directory (`~/Pictures/Screenshots` by
  default), or Save As opens a file picker. WebP encoding uses the optional
  `cwebp` command and AVIF encoding uses optional `avifenc`; PNG remains
  available without either encoder, and choosing an encoded format without its
  encoder reports an error instead of silently changing formats. All three
  formats preserve transparent erase holes. After saving, a floating result
  thumbnail offers Open, Copy, Folder, Trash, and Close actions. Open and Folder
  use optional `xdg-open`; Trash uses `gio` to move the image to the desktop
  trash, and reports an error if that tool is unavailable.
  The zoom magnifier shows the pointed pixel's HEX and RGBA values and Ctrl+Shift+C
  copies them; this color readout requires optional ImageMagick `magick` and
  `od` from coreutils. Without either, zoom remains available but color sampling
  does not.
  The editor's Copy text action runs optional Tesseract OCR on the selected
  region (or full display) and copies recognized text to the clipboard. Choose
  one or more installed language model codes in the Screenshot settings, joined
  with `+` (for example `eng+spa`); available codes are shown there. Tesseract
  language data can be installed from the settings on Arch Linux using optional
  `pkexec` and `pacman`; on other distributions, install the matching
  `tesseract-data-*` packages with the system package manager. The editor's
  Select text action shows selectable OCR word boxes; drag across words and use
  Ctrl+C to copy the selection, or Escape to close the text layer. Emoji and
  Nerd Font private-use icons depend on model support and may not be recognized.
  OCR uses the optional `tesseract` command and `wl-copy`; without Tesseract,
  image capture and image-copy actions remain available, but text extraction
  does not. Without `pkexec` or `pacman`, language models can still be installed
  manually.
  Escape cancels. The editor toolbar's Copy button and Ctrl+C copy the captured
  region, or the full display if no region was selected; Ctrl+S saves it, and
  Ctrl+Shift+S does both. Copying requires the optional `wl-copy` command from
  `wl-clipboard`; without it, saving still works.
  The screenshot capture shortcut is persisted and restored on startup.
  Applying a new chord checks Hyprland's active binds and Lua config for
  conflicts, using `find` for the config scan; if the check cannot complete,
  the new shortcut is not installed. The selector requires a compositor and
  Quickshell build that support monitor screencopy and `wlr-layer-shell`.
  The live annotation overlay uses the same drawing tools and is toggled by
  `Super+X` by default; its Capture button opens the screenshot selector and
  carries the ink into the editor. Pointer passthrough defaults to
  `Super+Shift+X`, can also be toggled from the overlay, and shows a separate
  Resume button while active. Both shortcuts are conflict-checked and
  configurable from the screenshot settings. If the optional native input
  helper is unavailable, passthrough stays disabled while live annotation
  remains usable.
- **Bar backdrop blur (optional):** The bar's Blur option marks the bar surface
  as a blur region through Quickshell's Wayland background-effect support. The
  compositor must support `ext-background-effect-v1`; when supported, the
  compositor blurs only the desktop behind the bar, leaving bar content sharp.
  The option starts off and does not change the compositor's global blur
  setting. On compositors without this protocol, the option has no visual
  effect.
- **Wallpapers:** MyQuickshell renders a per-screen background layer, black by
  default. The clock calendar overlay opens the wallpaper library, where you
  can choose a local file, add multiple folders, set a solid hex color, or use
  an HTTP(S) media URL. Images and animated GIFs use Qt Quick's image provider.
  Folder scanning also finds audio and video files, QML scenes, and 3D models.
  It scans each configured folder's direct contents, including symlinks to
  files; add a nested folder separately to include it. AV1/AVIF files are
  recognized alongside common image, audio, and video formats. The library
  groups items by configured folder, with collapsible groups and per-folder
  removal.
  The wallpaper shortcut opens a separate Omarchy-style image-card switcher;
  the clock overlay retains the full library and settings. Slideshow rotation
  and cover/contain fitting are configurable and persisted in `settings.json`.
  File and folder selection uses the optional Zenity portal/GTK chooser when
  available, with Qt Quick dialogs as a fallback.
- **Wallpaper videos and streams (optional):** Requires the Qt Multimedia QML
  module and a media backend with codecs/network protocols for the selected
  source. Video playback loops when possible and supports audio; the library
  overlay exposes play/pause, seek, mute, and volume controls when the source
  has audio. Audio-only files can also be selected as wallpapers. Their
  playback-synchronized visualizer uses an amplitude envelope decoded from the
  actual audio. Optional Python 3, `ffmpeg`, and `ffprobe` generate that
  waveform; without them, audio playback continues but the waveform is
  unavailable and the library reports the analysis error. The optional
  `yt-dlp` dependency resolves YouTube page URLs to direct streams; without it,
  direct media URLs and local files continue to work, but YouTube pages cannot
  be played. YouTube quality defaults to the highest available video stream,
  with separate audio when available, and optional maximum-resolution caps;
  caps fall back to the best available lower resolution. If separate tracks
  aren't available, it uses the best combined stream. If the module, resolver,
  or source format is unavailable, the wallpaper falls back to the shell
  surface color and the library reports the error. On exposed wallpaper areas,
  two-axis trackpad scrolling pans video and pinching zooms it; a mouse's
  horizontal wheel pans and vertical wheel zooms.
- **Wallpaper 3D (optional):** GLB/GLTF assets load through Qt Quick 3D
  AssetUtils and require the system Assimp importer (`assimp` on Arch); Qt Quick
  3D `.mesh` assets use the Qt Quick 3D QML module. Custom `.qml` wallpaper
  scenes can also be chosen or found in wallpaper folders; these run as QML
  components, so only add trusted scene files. Without the required Qt Quick 3D
  modules or Assimp importer, ordinary image, video, and color wallpapers
  remain available and an error is shown for a selected 3D model. On exposed
  wallpaper areas, two-axis trackpad scrolling orbits a 3D model and pinching
  zooms it, and twisting during the gesture rolls it. A mouse's horizontal
  wheel orbits and vertical wheel zooms; hold the right button while scrolling
  to roll. Alternatively, double-click the model to toggle roll mode, where
  scrolling in either direction rolls it; double-click again to exit. Models
  without their own scene background use the current theme surface color.
- **App-window wallpaper previews (optional):** choose an open app window to
  show its live preview as the wallpaper, with Pause/Resume controls to hold a
  still frame. Capturing a window requires compositor support for
  `hyprland-toplevel-export-v1`; if the window closes or capture is unavailable,
  the wallpaper falls back to the theme surface.
- **Desktop surface:** MyQuickshell renders desktop icons over its wallpaper
  layer without starting `pcmanfm-qt --desktop`, so the desktop layer never
  takes keyboard focus. It reads the XDG Desktop folder, opens launcher files
  with `gio launch`, opens other files and folders with `xdg-open`, and provides
  a right-click menu for creating a folder, refreshing or hiding icons, opening
  the Desktop folder, changing wallpapers, and starting screenshots. The menu
  can route pointer input to either the desktop controls or interactive
  wallpaper content; right-click remains reserved for opening that menu.
  Select an installed XDG icon theme in the desktop menu. Icons support
  Ctrl/Shift and marquee multi-selection, and can be dragged to reposition;
  positions are saved in shell settings. Choose Small, Medium, Large, or Extra
  Large icons from the same menu, or set any custom integer size from 1 to 512
  pixels. Drag files onto the desktop to copy or move
  them, onto folders or Trash to transfer/delete them, or onto application
  launchers to open them with that application. File operations use optional
  `gio`; without it, desktop icon rearrangement still works but file transfers
  and Trash drops are unavailable. Item menus include Open, Open in the default
  file browser, Cut/Copy/Paste, Rename, Properties, Move to Trash, and confirmed
  permanent deletion. Rename uses a short-lived focused dialog; permanent
  deletion uses `rm -r` only after confirmation, while Move to Trash remains
  available as the reversible alternative. The desktop surface itself remains
  non-focusable. Clipboard file operations require
  optional `wl-copy`/`wl-paste` from `wl-clipboard`. Archive menus offer Extract
  Here and Extract To using optional `file-roller`; without it, archives can
  still be opened with their default application. Explicit file-manager
  shortcuts (such as Computer, Network, and Trash) open in the default file
  browser selected for `inode/directory`; this lookup uses optional `xdg-mime`,
  and launching that browser uses `gio`. Other files and links open through
  optional `xdg-open` and their default applications. Other desktop launcher
  activation also uses `gio launch`. Desktop scanning and custom icon theme
  discovery require the system `find` utility; without it, desktop icons cannot
  be listed or refreshed and only the system icon theme is available.
- **Wallpaper keyboard shortcut:** In the wallpaper library, record a chord
  and apply it to check Hyprland's reported binds, then install it through
  Hyprland's dynamic Lua binding API. The selected chord is persisted in
  `settings.json`; the binding is unbound on orderly shell shutdown. No
  Hyprland config module or reload is required. A conflict or failed query
  leaves the current binding unchanged. The check parses literal and
  statically-resolvable `hl.bind` expressions from Lua config files as well as
  consulting the live bind list. Runtime-generated binds that are not
  represented in source and are omitted from Hyprland's list cannot be found.
- **Workspace overview (optional):** the [ScrollOverview Hyprland
  plugin](https://github.com/yayuuu/hyprland-scroll-overview) provides the live
  overview opened by right-clicking the workspace pill background. Numbered
  workspace buttons continue to provide their own previews and workspace
  switching without the plugin; the overview action reports an error if it is
  unavailable. Install with `hyprpm add
  https://github.com/yayuuu/hyprland-scroll-overview`, enable with
  `hyprpm enable scrolloverview`, and reload plugins with `hyprpm reload`.
  Hyprland plugins are ABI-sensitive; use a build compatible with the exact
  installed Hyprland version.
- **Battery power modes (optional):** ASUS laptops use `asusctl` to select
  Quiet, Balanced, and Performance profiles. Other systems use
  `powerprofilesctl` from power-profiles-daemon for the profiles supported by
  that daemon. Battery and connected-device information remain available if
  the relevant tool is missing; the overview reports when profile control is
  unavailable.
- **Brightness controls (optional):** `brightnessctl` enumerates and adjusts
  detected screen backlights and keyboard backlights in Quick Settings.
  Devices are shown as separate cards with type/current level, individual
  sliders, and a per-screen pin; the shared slider controls the pinned devices.
  Screen backlights also support an optional exponential slider curve.
  Brightness controls are omitted when the tool is unavailable or no supported
  backlight devices are detected.
- **Network interface details (optional):** `iproute2` supplies the active
  route and interface address/counters shown in Quick Settings; `iw` adds
  Wi-Fi signal, frequency, and transmit-rate details. If either tool is
  unavailable, Wi-Fi scanning and NetworkManager controls still work, while
  the affected live detail fields are omitted.
- **Network connection management (optional):** `nmcli` from NetworkManager
  lists saved connections and provides VPN and DNS controls. If it is
  unavailable, those connection-management controls are unavailable; interface
  details from `iproute2` and `iw` continue to work.
- **Weather and online lyrics (optional):** `curl` fetches weather/location
  data and remote lyrics. Without it, weather lookups are unavailable and
  lyrics can only come from metadata embedded in the current track; the rest
  of the shell and local playback continue to work.
- **Captive Wi-Fi sign-in (optional):** When NetworkManager connectivity
  checks are enabled, Quick Settings detects captive portals and offers a
  sign-in action. It opens the plain-HTTP connectivity-check URL in the
  system's default browser so the network can redirect to its login page. If
  connectivity checks are unavailable or disabled, the action remains
  available for manual sign-in on connected Wi-Fi networks. A working system
  URL handler/browser is required; the shell does not depend on Omarchy's
  portal helper.
- **Bluetooth pairing (optional):** Pairing, trust, and connection prompts use
  `bluetoothctl` from BlueZ. Without it, Quickshell's Bluetooth device
  discovery and status remain available, but pairing through the shell does
  not work.
- **Bluetooth audio profile details (optional):** `wpexec` from WirePlumber
  reads the active PipeWire Bluetooth profile so Quick Settings can show the
  negotiated codec and profile. If `wpexec` is unavailable or no active audio
  profile is exposed, the rest of the Bluetooth device details remain
  available and the codec fields report that status.
- **Hyprland Quick Settings tools (optional):** `hyprpicker` samples a color
  from the screen; without it, screen sampling is unavailable, but the
  in-shell color picker remains available. `hyprsunset` provides the
  night-temperature control; without it, that control reports that the
  feature is unavailable.
- **Headphone connection volume rule (optional):** WirePlumber 0.5 applies a
  one-time volume adjustment when wired or Bluetooth headphones connect. The
  Sound settings offer first-use setup only if the matching per-user rule is
  absent; the limit and enable switch are configurable there. Installing or
  changing the rule updates only the user's WirePlumber files and restarts the
  user service through `systemctl --user` after confirmation. Without
  WirePlumber or a working systemd user service, regular volume controls
  continue to work, but the connection rule is unavailable.
- **Neovim backend (optional dependencies):**
  - `nvim` (Neovim executable) runs as a headless embedded child process.
  - Python 3 runs the repository's `Services/NotesNvimBridge.py` adapter.
  - The Python `pynvim` package connects the adapter to Neovim's embedded RPC
    interface. It can be installed with `python -m pip install --user pynvim`
    or through the system's Python package manager.
  - Native multicursor editing and display require Neovim 0.13 or newer.
    Earlier Neovim versions retain normal Vim editing and Visual selections,
    but do not provide native multicursors.
  - The adapter exchanges JSON-line requests and buffer/cursor/mode snapshots
    with the QML `NotesService`. Each Notes document has a corresponding
    Neovim buffer. The QML editor forwards keyboard input and cursor placement
    to Neovim and displays the returned buffer and Neovim-provided syntax
    groups in the shell theme; its command prompt forwards Ex commands,
    including buffer navigation. Input and state snapshots use separate
    Neovim RPC connections so pending multi-key commands do not block later
    keystrokes. Neovim's own UI is not rendered.
  - The launcher can use the same optional Neovim/Python/`pynvim` dependencies
    for its single-line editor. It starts a separate clean, temporary instance
    and does not reuse Notes or lock-screen buffers; without the backend, the
    launcher uses Qt Quick text input.
  - The lock screen can also use this Neovim/Python/`pynvim` setup for password
    input. It starts a separate clean, temporary Neovim instance with file
    writes, swap files, undo files, and persistent history disabled; it never
    reuses a Notes buffer. Neovim 0.13+'s built-in multicursors and macros work
    in the single-line field; the lock surface renders extra cursors and shows
    the active macro register. Neovim command/search lines and their cursor are
    rendered by the lock surface, with command text concealed along with the
    password. Enter unlocks from Neovim normal and insert modes; in command
    and search lines it is sent to Neovim. Shell, Lua, file, system clipboard,
    and other unsafe Ex commands are blocked, while single-line editing
    commands and substitutions without expression or newline replacements
    remain available.
    In-memory undo is available, but submitting a password clears the buffer,
    multicursors, registers, and undo history. If the optional backend is
    unavailable, lock input falls back to Qt Quick's built-in password field
    so the session can still be unlocked.
  - MyQuickshell does not vendor Neovim, Python, or `pynvim`. If Neovim, Python,
    `pynvim`, or backend startup is unavailable, Notes uses the built-in Qt
    Quick `TextArea`, the launcher uses Qt Quick text input, and the lock screen
    uses its built-in password field.
- **Notes file chooser (optional):** Qt tries Zenity with
  `GTK_USE_PORTAL=1` first so GTK requests the desktop's default file chooser
  through `xdg-desktop-portal` when available. If that fails or is unavailable,
  MyQuickshell tries Zenity's GTK chooser directly, then falls back to Qt Quick's
  `FileDialog`. Install `zenity` to enable the first two chooser options; a
  portal service and a desktop-specific portal backend (such as KDE's) are
  optional and let the portal select the desktop's preferred picker.

## License

MyQuickshell is licensed under the [GNU General Public License v3.0](LICENSE) —
anyone distributing a shell derived from this code must release it under the
same license with complete source, so derivative projects stay open source.
There is no warranty, to the extent permitted by law.

Copyright (C) 2026 mmj2023

## Showcase

![MyQuickshell desktop bar showcase](assets/MyQuickshell-showcase_full_desktop.webp)

## Structure

- `shell.qml` - entry point
- `Common/` - app-wide singletons (`Theme`)
- `Services/` - headless singletons that talk to the system
- `Modules/Bar/` - the visible top bar
- `Modules/Bar/Widgets/` - reusable widgets (Clock, Workspaces, SystemTray)
- `Modules/Lock/` - Wayland session-lock surfaces and authentication UI

## Running

```sh
cc -o myqs_nob nob.c # bootstrap the C build driver once
./myqs_nob run       # foreground
./myqs_nob run-detach # background (daemonized)
./myqs_nob --debug lock-preview # toggle the non-locking lock-screen preview
./myqs_nob stop      # stop instances launched from this project
./myqs_nob log       # follow project logs and print instance IDs
```

The driver executable must be named `myqs_nob`; do not bootstrap it as `nob`.
Before investigating runtime errors, check `./myqs_nob log` first whenever a
shell instance is already running; it follows the log until interrupted.
The `myqs_nob run` commands build the native CPU/memory and GPU helpers and register
the shell's desktop entry under `$XDG_DATA_HOME/applications` (or
`~/.local/share/applications`) so desktop portals can resolve its application
ID. Run `./myqs_nob install-desktop` separately if you launch the shell directly.
The Makefile remains available as a legacy interface and requires `make`.
Use `./myqs_nob log -i <instance-id>` to follow a specific Quickshell instance;
unique ID substrings are accepted. Additional `qs log` options are passed through.

Launching the shell directly also prompts to build missing native helpers.
Choose **Not now** to continue with the shell/awk fallbacks; the prompt will
appear again on a later launch until the helpers are built.

or directly:

```sh
quickshell -p .            # foreground
quickshell -p . -d         # daemonized
```

## GPU collector comparison (developer-only)

`./myqs_nob gpu-probe-benchmark` builds temporary C and Haskell versions of the DRM
fdinfo scanner and compares them with the shell/awk fallback. It checks fixture
parity, then reports live scan timing; it requires Python 3, a C compiler, GHC,
Bash, `find`, and `awk`. These tools are needed only to run the comparison;
GHC is optional for normal operation.

`./myqs_nob system-stats-benchmark` compares the C CPU/memory collector with its
shell/awk fallback, verifies exact output parity on a fixture, and reports live
scan timings. It requires Python 3, a C compiler, Bash, and `awk`.

## QML modules

| Import          | File              |
|-----------------|-------------------|
| `qs.Common`     | `Common/qmldir`   |
| `qs.Services`   | `Services/qmldir` |
| `qs.Modules.Bar`| `Modules/Bar/qmldir` |
| `qs.Modules.Bar.Widgets` | `Modules/Bar/Widgets/qmldir` |

## Theming

All colors, spacing, and typography come from `Common/Theme.qml` (Material 3
tokens: `surfaceContainer`, `onSurface`, `primary`, ...). Widgets reference
theme tokens instead of hardcoding values.

## Adding a backend (IPC seam)

`Services/DMSService.qml` is a no-op seam for a future backend (Go/Python/Rust/
C/C++). It reads a socket path from `$MYSHELL_SOCKET` and exposes
`backendAvailable`, `sendRequest()`, and `subscribe()`. Hook your backend
process here without touching the UI.

<details>
<summary>AI assistance</summary>

This project has been developed with assistance from GitHub Copilot, OpenCode,
and Antigravity. AI-generated changes are reviewed and validated by the project
maintainer.

</details>
