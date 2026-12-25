# MyQuickshell — Tasks

## Goal

Make MyQuickshell a real shell, not a toy bar. Deliver this session:

1. **Bar** that matches the user's **actual current DMS look** (dynamic matugen,
   teal palette derived from `high_res_blue_green_space.jpg`, scheme-content).
2. **Fix system tray clickability** (currently broken).
3. **Omarchy-style universal launcher** (data-driven, with inline settings and
   toggles), rendered in a DMS-spotlight-style modal, and styled like DMS.

The full DMS-style **settings app** is a documented **later phase** (out of
session scope, per user decision). The launcher gets a settings button that will
summon that future settings app.

Architecture follows a **hybrid** model:
- **Launcher**: omarchy's data-driven menu engine (JSONC entries, `action` /
  `checked` / `when` semantics, submenu drilldown, batched guard eval) blended
  with DMS's window/frame style and DMS trigger prefixes.
- **Config**: DMS's SPEC-driven JSON store (`settings.json`, defaults /
  coerce / onChange hooks, version + migration).
- **Theming**: full local matugen pipeline — run the `matugen` CLI directly
  (self-contained, no dependency on DMS's `dms matugen` Go binary), write a
  colors JSON, watch it, map to tokens exactly like DMS `Theme.qml`.

## Reference facts (verified this session)

- DMS is currently **running** on Hyprland (`dms run` + `qs`), eDP-1
  1920x1080 @ scale 1.25, bottom bar reserved 34px.
- Current live palette (`~/.cache/quickshell/DankMaterialShell/dms-colors.json`):
  primary `#85d4cf`, surface `#101414`, surfaceContainer `#1c2020`,
  surfaceContainerHigh `#272b2a`, Highest `#313635`, onSurface `#e0e3e2`,
  surfaceVariant `#3e4948`, onSurfaceVariant `#bec9c7`, outline `#889391`,
  tertiary `#d8bbf8`.
- Matugen source: `~/Pictures/Wallpapers/high_res_blue_green_space.jpg`,
  `matugenType: "scheme-content"`, mode dark. `matugen` 4.2.0 is installed.
- DMS `settings.json` (user's real config) shows: cornerRadius 11, fontScale
  0.94, monoFontFamily JetBrainsMono NF, 24h clock, `yyyy-MM-dd`, widgetBg "sc",
  widgetTransparency 0.65, dock enabled (auto-hide, group-by-app), launcher logo
  OS-mode/primary color.

---

## Phase 0 — Foundation: DMS-style SPEC/JSON config store

- [ ] Add `Common/Settings/SettingsSpec.js`, `SettingsStore.js`, `SpecUtil.js`
      reproducing DMS's declarative-spec config pattern (self-contained, no
      DMS dependency).
- [ ] Add `Common/SettingsData.qml` (`pragma Singleton`) exposing module-level
      properties + `set(key, value)`, backed by
      `~/.config/myquickshell/settings.json` with `configVersion` + migration.
- [ ] Keys needed now: `cornerRadius`, `fontScale`, `monoFontFamily`,
      `clockFormat`, `clockDateFormat`, `popupTransparency`,
      `widgetTransparency`, `widgetBackgroundColor`, `matugenScheme`,
      `matugenSourceImage`, `matugenMode`, `showDock`, `currentThemeName`,
      bar layout (left/center/right widget lists), launcher settings.

## Phase 1 — Dynamic matugen theming (full local pipeline)

- [ ] Add a matugen template (JSON) mirroring DMS `dank.json` shape: `dank16` +
      full `colors.dark/light` Material-M3 keys (so mapping matches DMS).
- [ ] `Services/MatugenService.qml`: run `matugen image <img> --type <scheme>
      --mode <mode> --template <tpl>` as a subprocess writing
      `~/.cache/myquickshell/dms-colors.json`; debounced re-run on wallpaper /
      scheme / mode change; `matugenAvailable` from `command -v matugen`.
- [ ] `Common/Theme.qml`: replace static palette with a `FileView`-watched color
      source; `getMatugenColor(path, fallback)` maps `colors[mode]` material
      keys -> Dank tokens exactly like DMS (primary, surface, surfaceContainer*,
      onSurface, surfaceVariant, onSurfaceVariant, outline, tertiary, tint).
- [ ] Keep a built-in fallback palette so the shell still loads without matugen.

## Phase 2 — DMS-style Bar

- [ ] Build a `BasePill`-style bar widget base: rounded pill, hover color =
      blend(base, primary, ~0.1), ripple, transparency blend from
      `widgetTransparency`, optional outline, `barIconSize/barTextSize` scaling
      off `barThickness`.
- [ ] Bar content mirrors the user's DMS `barConfigs` layout:
      - left: launcher button, workspace switcher, running apps, focused window
      - center: clock, weather placeholder, system tray
      - right: clipboard, notifications, cpu/mem/disk, battery, control-center
        button (a `settings` entry point)
- [ ] Widget order/model driven by SettingsData left/center/right lists.
- [ ] Theme token scaling (`fontScale`, barHeight 34-ish vs DMS 48 — match the
      user's look via `widgetThickness`/`barThickness` ratio).

## Phase 3 — Fix tray clickability

- [ ] Debug current Repeater over `SystemTray.items`; switch to iterating
      `SystemTray.items.values` (DMS pattern) so each delegate gets the real SNI
      item object with its methods.
- [ ] Wire left-click `activate()`, right-click menu via `display()`/fallback,
      `onlyMenu` handling; hover/pressed states.
- [ ] (Stretch) overflow popup when too many items — keep simple first.

## Phase 4 — Universal launcher

- [ ] `Modals/Launcher/` — one modal surface: `PanelWindow` overlay (like
      omarchy `Menu.qml`) inside a DMS-spotlight-style centered card.
- [ ] Data-driven menu: JSONC `menu.jsonc` (dotted IDs, `action`/`checked`/
      `when`/`disabled`, `aliases`, `icon`), parse it with
      `watchChanges: true`.
- [ ] `MenuModel.js` (pure JS, `.pragma library`) replicating omarchy scoring:
      substring filter (every whitespace term must match name/alias/desc),
      tiered `searchScore`, depth/order tiebreaks.
- [ ] Search merges menu items + DesktopEntries apps (via
      `Quickshell.Services.DesktopEntries`) (+ providers later).
- [ ] Providers: batched bash guard evaluation like omarchy `guardScript()`;
      `apps` provider natively.
- [ ] Keyboard: keyCatcher with Up/Down/PgUp/PgDn/Enter/Esc/Delete, drilldown
      navStack, `revealCursor`.
- [ ] Inline settings sections: Style > Theme / Background / Bar position &
      transparency; Toggle > nightlight / top bar / window gaps / touchpad;
      Setup > default browser / terminal.
- [ ] Launcher opens via keybind + a launcher button on the bar; has a
      `settings` button summoning the future full settings app.
- [ ] (Stretch) DMS trigger prefixes (`@` web, `=` calc, `.` emoji, `>` shell).

## Phase 5 — DEFERRED to a future session (documented here for reference)

- [ ] Full DMS-style settings app: sidebar Modal + per-tab Settings pages,
      `SettingsToggleRow` pattern, settings search.
- [ ] Dock, control center, notifications, OSD, lock modules.
- [ ] Plugins system (DMS `PLUGINS/`).

## Launcher feature analysis — expanded implementation backlog

The launcher is an in-shell, data-driven surface, not a Walker process wrapper.
Keep providers lazy and bounded; treat external launchers as feature references,
not dependencies or promises of exact API compatibility.

| Reference | Features to adopt |
| --- | --- |
| [Omarchy menu](https://github.com/omacom/omarchy/blob/v4-6-1/docs/menu.md) | JSONC menu tree, searchable actions, aliases/descriptions, submenu navigation, guards, lazy providers, and user overrides. |
| [Walker](https://walkerlauncher.com/docs/providers) | Provider prefixes, desktop keywords/actions, usage-aware app ranking, command history, files, web search, calculator, clipboard, symbols, and custom menus. |
| [Dux / DankMaterialShell](https://duxlabs.dev/docs/1.6/dankmaterialshell/plugins-overview) | Lightweight launcher extensions contributing searchable items through a trigger and execute contract. |
| [KRunner](https://userbase.kde.org/Plasma/Krunner) | App and command launching, recent-result recall, calculator/unit conversion, and task-oriented runners. Its command runner itself does not provide completion. |
| [PowerToys Run](https://learn.microsoft.com/en-us/windows/powertoys/run) | Direct-activation providers, app/file/window search, command and URI execution, calculator, time/date, conversions, hashes, web search, and cross-provider history. |
| [Raycast](https://manual.raycast.com/search-bar) | Inline autocomplete, extension commands, quick actions, clipboard/snippet workflows, and discoverable command affordances. |
| [Alfred](https://www.alfredapp.com/help/workflows/) | Workflow composition, keyword-triggered actions, file navigation, and reusable automation. |

### Remaining requirements

- [ ] Unified, scored results for applications and desktop actions, shell
      commands, current windows, settings, and menu actions.
- [ ] Provider modes: normal search, `>` shell, `=` calculator, `@` web, `/`
      file search, and `?` settings; providers stay lazy and bounded.
- [ ] JSONC user menu overlay with checked/disabled/conditional states,
      keyboard drilldown, and actionable parse errors.
- [ ] Persistent bounded history, history suggestions, and shell
      command-name completion.
- [ ] Safe calculator (never evaluate arbitrary input as JavaScript);
      cancellable file search with a graceful slow fallback.
- [ ] Searchable access to every current Quick Settings panel and
      SettingsData-backed option.
- [ ] Optional clean headless Neovim line editor, with Qt text editing when
      Neovim/Python/pynvim is unavailable.
- [ ] Temporary Super+Space takeover, restoring the previous Lua binding on
      disable and shell exit; provide manual invocation/config example and
      status in Quick Settings/Diagnostics.
- [ ] Clipboard history, snippets, bookmarks, URI/web search, app
      frecency/pinning, and optional terminal mode.
- [ ] Installable user plugins with a stable manifest/trigger/result/execute
      contract; do not evaluate arbitrary provider guards per keystroke.
- [ ] Focused tests for matching, JSONC, provider routing, completion/history,
      binding restoration, and the no-Neovim fallback.

## Carved-out feature — Persistent terminal and agent session manager

This is a separate feature track, not a small extension to the captured-output
Fastfetch widget. Deliver a full session-management application, an
interactive Quickshell drop-down, and a terminal-based TUI that attach to the
same sessions.

### Product goals

- [ ] Evolve the current system-info terminal view into an interactive terminal
      surface while preserving its configurable command and theming.
- [ ] Provide a standalone application for browsing, creating, organizing, and
      interacting with terminal sessions, plus a keyboard-toggleable overlay
      usable from anywhere in the shell.
- [ ] Provide a TUI client that runs inside an ordinary terminal and attaches
      to the same persistent sessions as the desktop clients. It should support
      session discovery, create/attach/detach, and keyboard-driven navigation;
      progressively add panes, layouts, scrollback, and session operations.
- [ ] Support simultaneous desktop and TUI clients without making any client
      the owner of the underlying processes. Define terminal-size negotiation,
      input/focus ownership, and what each attached client sees when another
      client resizes a shared pane.
- [ ] Keep sessions alive when any desktop UI or TUI client closes or detaches,
      or the shell reloads. Define reboot/crash recovery separately: restore
      agent sessions using their native resume support or restart recipes; do
      not imply arbitrary processes survive a reboot.
- [ ] Add agent-aware status and lifecycle support: working/waiting/done state,
      native session identity, resume command, and clear restore failures.
- [ ] Grow toward tmux/Rex/Herdr-style workflows: named project sessions,
      panes/workspaces, session discovery, and scriptable control. Keep the
      initial scope small and add these capabilities incrementally.

### Architecture and engine decision

- [ ] Separate the persistent session runtime from both UIs. It owns PTYs,
      process/session metadata, logs, and agent integrations; the app and
      overlay attach as clients rather than owning session lifetime. The TUI
      must use this same runtime and attach protocol, not launch a second copy
      of a session or make the client terminal own its lifetime.
- [ ] Design the attached-pane rendering contract for both graphical and TUI
      clients. Preserve terminal cell attributes, cursor state, scrollback,
      input, resize, and terminal replies; captured plain text is not an
      acceptable substitute for an interactive pane. Keep client-terminal
      capabilities and limitations explicit.
- [ ] Prototype terminal rendering and input before replacing the current
      ANSI-output widget. Evaluate libghostty's embeddable API for an in-process
      terminal surface; keep the terminal engine behind a replaceable boundary.
- [ ] Treat Kitty the terminal application and Kitty terminal protocols as
      distinct options. Kitty offers remote control of its own windows, not a
      libghostty-style embeddable widget API; use it as a separate-window
      frontend only if that tradeoff is acceptable. Prefer Kitty-protocol
      support where the selected embedded engine provides it.
- [ ] Decide whether to use tmux or another existing multiplexer for the first
      persistent-session backend versus implementing a PTY/session service.
      Record the choice and its limitations before committing to a backend.
      Evaluate the TUI as a first-class attach client in that decision, not as
      an unrelated terminal multiplexer.
- [ ] Keep agent integrations modular and use supported hooks/APIs to save
      session IDs, status, and resume/restart commands; do not rely solely on
      terminal screen scraping.

### Delivery sequence

- [x] Initial QML/C-ABI bridge smoke: load a native QML module linked to
      libghostty-vt; verify chunked VT/UTF-8 input, screen snapshots, cursor
      render state, and resize.
- [x] Headless terminal surface proof: paint Ghostty cell colors, text, styles,
      selection, and cursor through a Qt Quick item; encode Qt keyboard input
      with Ghostty's terminal-aware key encoder, including Kitty keyboard
      mode; render static Kitty raw-RGBA, zlib-compressed RGB, and PNG images
      (using a test-host PNG decoder callback) and a two-frame animation
      scheduled through libghostty-vt's animation API; exercise OSC 52 and
      Kitty clipboard read/write callbacks with synthetic C-ABI host data;
      verify an externally owned test PTY round trip and terminal query
      replies, rendered output, and geometry-driven resize offscreen. This
      libghostty-vt surface is now loaded by the live shell and attached to
      runtime PTYs from the Fastfetch widget; system clipboard consent remains
      open.
- [x] Runtime foundation prototype: provide a same-user Unix-socket protocol
      for creating/listing/closing sessions, attaching as a single controller
      or read-only observer, replaying bounded output history, forwarding input,
      and resizing a PTY. The standalone runtime owns child processes outside
      Quickshell's lifecycle. This is not yet a managed daemon, persistent
      metadata/recovery system, or shell/TUI client.
- [x] Cross-process renderer/runtime transport proof: attach the Ghostty VT
      QML item to a session owned by the Python runtime; verify replay, live
      output rendering, keyboard input, terminal query replies, and PTY resize
      over the Unix socket. The native item is now promoted to the
      `Modules/Terminal` shell module and can create or attach a runtime session.
- [ ] Spike: prove an interactive terminal can render, accept keyboard input,
      resize, and run in the current Quickshell/Wayland environment. Record
      engine, packaging, and lifecycle constraints.
- [x] Session foundation: define the local service/IPC protocol, session
      metadata and persistence, attach/detach behavior, and explicit
      shutdown/restore behavior. The runtime now has a same-user daemon startup
      path and `myqs_nob stop` sends shutdown IPC; reboot/crash recovery remains open.
- [x] Widget migration: the Fastfetch desktop widget supports a live
      `interactiveTerminal` libghostty pane and a captured ANSI fallback.
      Both modes are selectable in Desktop Widget settings; the native pane
      creates/attaches a runtime PTY and follows geometry, input, terminal replies,
      keyboard focus, mouse interaction, and viewport scrolling. It loads the
      Kitty/Ghostty terminal palette and supports configurable background
      transparency. Interactive sessions keep a shell alive after the configured
      command exits; the configured interactive login shell loads the user's
      normal startup files and Bash history path.
- [ ] Full app and overlay: build both clients over the same service. The
      overlay must acquire keyboard focus while open, release it when closed,
      and follow the repository's layer/fullscreen rules.
- [ ] Reusable pane foundation: extend the two-pane widget model into named,
      splittable panes with configurable Vim-style focus bindings, shared
      session metadata, and the same control protocol for TUI and GUI clients.
      The runtime now owns the initial workspace split, pane/session identities,
      and directional adjacency; the desktop widget consumes this model.
      General split trees and layout editing/persistence remain.
- [ ] TUI client: continue the ordinary-terminal frontend over the same session
      service; validate attach/detach without terminating sessions, interactive
      pane input/output, resize behavior, and coexistence with a desktop client.
      Core runtime-workspace and pane navigation is implemented; continue toward
      tmux-like layouts and workflows without promising feature parity prematurely.
- [x] Core TUI navigation: list runtime-owned workspaces and pane relationships,
      attach to the selected pane's existing session, and refresh workspace and
      standalone session entries from the same runtime.
- [x] Initial TUI slice: list sessions, create command sessions, control-attach
      with PTY input/resize, observe through a read-only attachment, detach
      with Ctrl+] while leaving the session process alive, and close a session
      only after confirmation. Tested through a pseudo-terminal. It forwards
      bytes to the host terminal rather than maintaining its own screen model;
      independent rendering, scrollback, panes, and shell integration remain
      open.
- [ ] Agent support: add one agent integration end-to-end first, including
      native resume and status reporting, then expand based on the integration
      contract.
- [ ] Add keybinding status to Settings > Diagnostics, ensure the responsible
      service has an explicit shutdown IPC path, document runtime/build
      dependencies and fallbacks in README.md, and add focused validation for
      session restore, attach/detach, and terminal input/rendering.
