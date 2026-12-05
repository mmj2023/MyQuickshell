# Gemini instructions

Follow the shared repository guidance in [`AGENTS.md`](AGENTS.md) and the
project conventions in [`.github/copilot-instructions.md`](.github/copilot-instructions.md).

Use `./myqs_nob` for this repository's build, run, and lint commands. Bootstrap
it with `cc -o myqs_nob nob.c` if needed; do not use `./nob`.
Before investigating runtime errors, if a shell instance is already running,
check `./myqs_nob log` first and stop only the log follower after collecting
the relevant output.

For Notes editing, follow the Neovim authority contract in `AGENTS.md`: active
headless Neovim owns buffer and editor state; QML documents are persistence
mirrors, and the editable Qt Quick text editor is only the unavailable-backend
fallback.
