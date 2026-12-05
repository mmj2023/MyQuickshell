# Copilot instructions for MyQuickshell

## Build, run, and validation

This project is a Quickshell desktop shell, not a conventional app with a test runner.

- Build the native CPU/memory and GPU collectors: `./myqs_nob build`
- Run the shell in the foreground: `./myqs_nob run`
- Run it detached: `./myqs_nob run-detach`
- Stop the detached instance: `./myqs_nob stop`
- Lint the QML project: `./myqs_nob lint`
- Direct shell start: `quickshell -p .` or `quickshell -p . -d` (run
  `./myqs_nob install-desktop` first so desktop portals can resolve the app ID)

The build driver executable is named `myqs_nob`. Bootstrap it once with
`cc -o myqs_nob nob.c`; it rebuilds itself when `nob.c` or `nob.h` changes.
Do not compile it as `nob` or use `./nob`. The Makefile remains available as a
legacy interface; new development and validation should use `myqs_nob`.

`./myqs_nob lint` is the repo's validation command. It runs `qmllint -I . shell.qml`
and all project QML files, excluding `.git`; this is the closest thing to a
project-wide check.

Before investigating runtime errors, if a shell instance is already running,
check it first with `./myqs_nob log`. This follows the shell log; stop only the
log follower after collecting the relevant output.

There is no automated unit test suite in this repo. For a focused validation of a single file, use the same QML linter approach directly, for example:

```sh
qmllint -I . Modules/Bar/Widgets/BasePill.qml
```

## High-level architecture

- `shell.qml` is the entry point. It creates a `Bar` for each screen via `Quickshell.screens` and mounts the panel as a Wayland layer surface.
- `Common/` holds shared, singleton state. `Theme.qml` is the Material 3 theme layer and `SettingsData.qml` is the persisted settings store.
- `Services/` contains headless singletons that bridge to compositor/system state and external processes: workspace status, system stats, tray, clock, Matugen theme generation, and the DMS backend seam.
- `Modules/Bar/` contains the top bar UI. `Bar.qml` and `BarBody.qml` define the overall shell layout; `Modules/Bar/Widgets/` holds the reusable bar widgets.
- `BasePill.qml` is the UI convention for bar entries: most widgets are pill-shaped, theme-aware, and follow a consistent hover/transparent styling pattern.
- The project uses QML module exports via `qmldir` files. Imports follow `qs.Common`, `qs.Services`, `qs.Modules.Bar`, and `qs.Modules.Bar.Widgets` instead of ad hoc relative imports.

The important architecture constraint is to keep compositor-specific logic and shelling out to `hyprctl`/system commands in `Services/*.qml`, while keeping widgets declarative and data-driven.

## Key conventions

- Follow the cross-agent theming and popup-spacing rules in the repository-root
  `AGENTS.md`; use it as the source of truth for consistent theme spacing and
  popup anchor coordinates.
- For Hyprland work, follow the Lua API and strict live-session safety
  requirements in `AGENTS.md` and `~/dotfiles/agent-guidance/`. Do not use
  deprecated pre-Lua syntax or probe the live compositor by default. A direct
  user request for a specific live query/probe authorizes that scoped
  read-only operation; do not ask again or expand it to unrelated probes.
- Prefer `pragma Singleton` for shared state. Global state is intentionally centralized in the `Common` and `Services` singletons instead of scattered across widgets.
- Use `Theme.*` tokens instead of hardcoded colors or spacing values. The design relies on Material 3 token names such as `surfaceContainer`, `primary`, `onSurface`, and the color helpers in `Theme.qml`.
- Persist settings through `SettingsData.qml`, not by creating ad hoc config properties in UI files. New configuration keys belong in the declarative spec in `Common/Settings/SettingsSpec.js` and are surfaced via `SettingsData.qml`.
- Treat system integration as a backend seam: `Services/DMSService.qml` is intentionally a no-op interface for future IPC/backend work, and `WorkspacesService.qml` abstracts compositor-specific workspace state behind a stable API.
- Keep UI widgets focused on rendering and binding to `Theme`/service data. Avoid calling external commands or reading compositor details directly inside `Modules/Bar/Widgets/*`.
- The bar is per-screen and layer-shell based. New UI contributions should follow the existing `PanelWindow` + `BarBody` pattern rather than creating independent floating windows unless the feature truly requires it.
- When adding or changing an external runtime/build dependency, document in
  `README.md` whether it is required or optional, the feature that uses it, and
  the fallback behavior. This applies to all agents and contributors.

## Notes editor backend authority

- When the optional headless Neovim backend is available, it is the sole source
  of truth for Notes buffer text, active document, cursor/mode, selections,
  command-line state, and syntax highlights. `NotesService` document/session
  data is a persistence mirror updated from accepted Neovim snapshots.
- Route editing keys and buffer-selection requests through the bridge. Only an
  explicit tab click or document lifecycle action may request a Neovim buffer
  selection; do not select buffers as a side effect of processing backend
  snapshots or changing the mirrored current index.
- Do not overwrite an existing Neovim buffer with mirrored QML text when
  selecting it. Seed a buffer from persisted text only when creating/mapping a
  new document buffer. Save from a fresh backend snapshot.
- The Qt Quick text editor is an editable fallback only while Neovim is
  unavailable. While Neovim is active, render its snapshots read-only and do
  not maintain a second editable copy or text-rendering overlay.

## Relevant repo notes

- README.md is the best source for the project shape and runtime requirements. It describes MyQuickshell as a self-contained Quickshell shell for Wayland compositors and notes the `hyprctl`/layer-shell dependency.
- The project is built around a DMS/omarchy-inspired architecture but is intentionally self-contained. The implementation details doc explains the intended design and is useful when adding new modules or matching existing conventions.
