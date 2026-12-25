# Shared agent instructions for MyQuickshell

## Build driver

This repository's build driver is `./myqs_nob`. Use it for build, run, stop,
desktop installation, and lint commands (for example `./myqs_nob lint`). If it
needs bootstrapping, run `cc -o myqs_nob nob.c`. Do not use `./nob` or build the
driver under the name `nob`. This applies to every coding agent and is also
documented in `.github/copilot-instructions.md`.

Before investigating runtime errors, if a shell instance is already running,
check it first with `./myqs_nob log`. The command follows the shell log; stop
only the log follower after collecting the relevant output.

Personal workspace behavior and live-Hyprland safety requirements are
versioned in `~/dotfiles/agent-guidance/AGENTS.md`. Read that file and its
`myquickshell-bar-and-notes` skill before changing bar layering, special
workspaces, fullscreen behavior, or Notes. Hide the bar per monitor for
ordinary fullscreen windows. When a special workspace is visible over a
fullscreen regular workspace on the same monitor, show the bar above the
fullscreen content; hide it if a window on the special workspace is
fullscreen. Documented, low-risk
read-only `hyprctl` queries may be run when useful after verifying their
syntax offline. Ask before any state-changing live action or any query/action
whose risk or effect is uncertain, including reloads, dispatches, runtime Lua
evaluation, and tests that affect windows or focus. If the current prompt
explicitly requests a particular live query or probe, that authorizes the
scoped read-only operation; do not ask again or extend it to unrelated probes.

Transient OSDs and notification toasts must use independent, content-sized
`PanelWindow` surfaces, not popups anchored to the bar. OSDs and critical
notification toasts that must remain visible over fullscreen windows use
`WlrLayer.Overlay`; low- and normal-urgency toasts may use `WlrLayer.Top` and
should be hidden during fullscreen, with their expiry paused until visible
again. Set `ExclusionMode.Ignore` and `WlrKeyboardFocus.None` so these
surfaces do not reserve workspace space or take keyboard focus. Do not change
the bar's fullscreen visibility or layer rules to solve OSD layering.

Hyprland on this host uses Lua-based configuration and control APIs. Do not
apply old dispatcher/config syntax from older versions; find the current
version's Lua API and signatures from offline documentation/source because
they may change. Do not probe APIs or enumerate/introspect C-backed objects
against the live compositor unless the current prompt explicitly requests that
specific probe; this kind of exploration has crashed Hyprland. Prefer offline
research, but use safe, documented read-only queries when runtime evidence is
needed. Ask before higher-risk or uncertain actions unless the current prompt
explicitly requests that specific read-only probe.

Every keybinding the shell attempts to install or manage must have an entry in
Settings > Diagnostics showing its configured shortcut and current status.
Add or update the diagnostics entry in the same change as the binding.
When replacing a configured bind, restore its prior definition on shortcut
changes and shell shutdown. `myqs_nob stop` must invoke the responsible
service's shutdown IPC before killing Quickshell; component-destruction
dispatch is only a fallback.

All AI coding agents working in this repository must follow these shared UI
theming and spacing rules, in addition to any tool-specific instructions.

## Theming and spacing

- Use `Common/Theme.qml` tokens for colors, typography, and design spacing.
  Do not introduce hard-coded colors or pixel gaps where a theme token applies.
- Use `Theme.cornerRadius` for rounded-rectangle surfaces, `Theme.hoverRadius`
  for compact hover highlights, and `Theme.pillRadius` for pill/circular icon
  targets. Avoid one-off numeric corner radii on interactive highlights so
  their shape stays consistent.
- Use the same theme token for the same visual relationship throughout the
  shell. In particular, the standard gap between a bar and a popup, and between
  a popup and its directly nested popup, is `Theme.spaceXS` (4 px). Do not mix
  raw offsets such as `4` or `8` with theme spacing for these relationships.
- Keep hover highlights and their hit areas inside the visible bounds of their
  owning pill or button. Do not use negative anchor margins to enlarge them
  beyond the pill; add internal padding within the control instead. Match
  sibling controls' highlight color, opacity, corner treatment, and the
  weather button's content-based vertical inset (`Theme.hoverVerticalInset`).
  Segmented bar-pill highlights should use this same vertical inset.
- Respect popup anchor coordinates: `anchor.rect` is relative to
  `anchor.window`. When a popup is anchored to another popup, calculate its
  position in that popup's local coordinates and include its height when
  placing it below. Do not reuse bar-relative coordinates as popup-relative
  coordinates.
- When matching gaps, compare the visible edge-to-edge distance, not just the
  anchor origin. Include popup borders, margins, and implicit dimensions in the
  calculation.
- Before changing spacing, inspect nearby widgets for the established token
  and anchoring pattern. Afterward, lint the changed QML and review every
  affected popup placement so equivalent gaps remain equivalent.

## Qt Quick Controls styling

Never ship an unstyled `ComboBox`, `Popup`, or other Qt Quick Control: Qt's
default control style does not match the shell theme. For every such control:

- Always define `contentItem`, `indicator`, `background`, `popup`, and
  `delegate` explicitly, using `Common/Theme.qml` tokens only (no default
  style colors or hard-coded hex).
- In popup item delegates, keep the label's text color constant
  (`Theme.surfaceText`); highlight state is conveyed by the background pill
  (`Theme.withAlpha(Theme.primary, 0.2)` + `Theme.hoverRadius`) alone. Do not
  switch the label to `Theme.primaryText`/`Theme.primary` on hover — this
  creates low-contrast, washed-out text.
- Popup `ListView`s must set `highlightFollowsCurrentItem: false` when
  `currentIndex` is bound to the delegate highlight; otherwise hover can
  trigger unintended auto-scrolling.

## Project conventions

- Follow `.github/copilot-instructions.md` for the project architecture,
  build, validation, and QML conventions. This file is the shared source for
  cross-agent UI theming and popup-spacing behavior.
- Whenever you add or change a runtime/build dependency, document whether it is
  required or optional, what feature uses it, and its fallback behavior in
  `README.md`. Keep this rule for all AI agents and contributors.
- Terminal PTYs must receive both cell-grid and physical device-pixel dimensions
  through `TIOCSWINSZ` on creation and resize. Keep pixel dimensions current
  even when the row/column count is unchanged; Kitty graphics clients rely on
  them for valid image placement geometry.
- For OCR features, preserve the user's selected input bounds through capture
  and processing. Verify which image region reaches OCR and assess recognition
  quality on representative images; successful execution or non-empty output
  alone is not sufficient validation. For `grabToImage` pipelines, use the
  actual OCR raster dimensions reported by the engine (such as Tesseract's TSV
  page row) for coordinate transforms, not requested target sizes or assumed
  device-pixel ratios.
- Keep UI widgets declarative and put compositor/system integration in
  `Services/`.

## Learning from corrections

- Across coding agents and tools, when a user rejects an approach or points
  out a better design, reassess the root cause against project standards
  before continuing.
- After resolving the issue, follow the global
  `~/dotfiles/agent-guidance/skills/solution-correction-retrospective/SKILL.md`
  to consider whether a reusable skill improvement should be proposed. Ask
  permission before creating or changing a skill.

## GitHub tooling

- A GitHub MCP server is configured (`tools.github.*` in OpenCode Code Mode).
  Use it for anything about remote repository state, instead of
  approximating with the GitHub website or plain `git`: issues, pull requests,
  releases and tags, code search across GitHub, file contents on a branch or
  PR, commit/PR history, labels, and for creating branches, commits, PRs,
  review comments, or requesting Copilot reviews.
- Keep plain `git` for local operations (status, diff, staging, local
  branching) and for pushing/pulling; use the API-shaped tools for
  GitHub-hosted resources that git cannot reach.
- Copilot CLI users in this repo additionally rely on its builtin github
  tooling; keep the two from colliding: do not push branches or open PRs with
  both tools for the same change.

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
- Use `qmllint -I . <changed-files>` for focused QML validation and
  `git diff --check` for whitespace validation.

## Shared Neovim integration

- Reuse `Services/NotesNvimBridge.py` for Neovim-backed shell features instead
  of adding a feature-specific Python bridge. Add an explicit bridge mode for
  a transient editor when isolation is needed; do not let it edit or persist
  Notes buffers.
- Reuse the shared `NotesService` Neovim key mapping and established
  snapshot/input protocol where applicable. Keep Neovim as the source of truth
  for cursor, mode, and selections, and render those snapshots read-only in
  QML while the backend is active.
