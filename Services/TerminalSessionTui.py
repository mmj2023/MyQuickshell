#!/usr/bin/env python3

import argparse
import base64
import json
import os
import select
import shlex
import signal
import socket
import sys
import termios
import tty
from pathlib import Path

from TerminalSessionRuntime import MAX_FRAME_BYTES, encode_frame, safe_runtime_directory


class TerminalSessionTui:
    def __init__(self, socket_path):
        self.socket_path = Path(socket_path)
        self.socket = None
        self.buffer = bytearray()
        self.pending = []
        self.request_id = 0
        self.sessions = []
        self.workspaces = []
        self.entries = []
        self.selection = 0
        self.original_terminal = None
        self.resize_pending = False
        self.status = ""
        self.confirm_close_id = None

    def _next_id(self):
        self.request_id += 1
        return self.request_id

    def _read_frame(self):
        while b"\n" not in self.buffer:
            data = self.socket.recv(65536)
            if not data:
                raise RuntimeError("terminal session runtime disconnected")
            self.buffer.extend(data)
            if len(self.buffer) > MAX_FRAME_BYTES:
                raise RuntimeError("terminal session response exceeded the frame limit")
        line, _, remainder = self.buffer.partition(b"\n")
        self.buffer[:] = remainder
        message = json.loads(line.decode("utf-8"))
        if not isinstance(message, dict):
            raise RuntimeError("terminal session runtime returned an invalid frame")
        return message

    def _request(self, operation, **values):
        request_id = self._next_id()
        self.socket.sendall(encode_frame({
            "id": request_id,
            "op": operation,
            **values,
        }))
        while True:
            message = self._read_frame()
            if message.get("id") != request_id:
                self.pending.append(message)
                continue
            if not message.get("ok"):
                raise RuntimeError(
                    message.get("error", "terminal session request failed"))
            return message

    def _refresh_sessions(self):
        previous_session_id = None
        if 0 <= self.selection < len(self.entries):
            previous_session_id = self.entries[self.selection]["session"]["id"]
        self.sessions = self._request("list")["sessions"]
        self.workspaces = self._request("list_workspaces")["workspaces"]
        sessions_by_id = {session["id"]: session for session in self.sessions}
        workspace_session_ids = set()
        self.entries = []
        for workspace in self.workspaces:
            for pane in workspace.get("panes", []):
                session_id = pane.get("session_id")
                session = sessions_by_id.get(session_id)
                if session is None:
                    continue
                workspace_session_ids.add(session_id)
                self.entries.append({
                    "workspace": workspace,
                    "pane": pane,
                    "session": session,
                })
        self.entries.extend(
            {"workspace": None, "pane": None, "session": session}
            for session in self.sessions
            if session["id"] not in workspace_session_ids
        )
        selected_index = next(
            (index for index, entry in enumerate(self.entries)
             if entry["session"]["id"] == previous_session_id),
            None,
        )
        if selected_index is not None:
            self.selection = selected_index
        elif not self.entries:
            self.selection = 0
        else:
            self.selection = min(self.selection, len(self.entries) - 1)

    @staticmethod
    def _display_text(value):
        return "".join(character if character.isprintable() else "?"
                       for character in str(value))

    @staticmethod
    def _write_terminal(data):
        view = memoryview(data)
        while view:
            written = os.write(sys.stdout.fileno(), view)
            if written <= 0:
                raise OSError("terminal accepted no output bytes")
            view = view[written:]

    def _draw_session_list(self):
        lines = [
            "\x1b[H\x1b[2J\x1b[1;36mMyQuickshell terminal workspaces\x1b[0m",
            "",
        ]
        if not self.entries:
            lines.append("No sessions yet. Press n to start a command.")
        shown_workspaces = set()
        for index, entry in enumerate(self.entries):
            session = entry["session"]
            workspace = entry["workspace"]
            pane = entry["pane"]
            if workspace:
                workspace_id = workspace["id"]
                if workspace_id not in shown_workspaces:
                    layout = workspace.get("layout", {})
                    axis = self._display_text(layout.get("axis", ""))
                    ratio = layout.get("ratio")
                    if isinstance(ratio, (int, float)):
                        layout_text = f"split {axis} {ratio:.0%}"
                    else:
                        layout_text = "split"
                    workspace_name = self._display_text(workspace["name"])
                    lines.append(f"Workspace: {workspace_name} ({layout_text})")
                    shown_workspaces.add(workspace_id)
            marker = ">" if index == self.selection else " "
            state = ("running" if session["running"]
                     else f"exited {session['returncode']}")
            if workspace and pane:
                name = self._display_text(pane["name"])
                role = self._display_text(pane.get("role", "pane"))
                neighbors = pane.get("neighbors", {})
                neighbor_names = {
                    candidate["id"]: self._display_text(candidate["name"])
                    for candidate in workspace.get("panes", [])
                }
                links = ", ".join(
                    f"{direction}={neighbor_names.get(neighbor, neighbor)}"
                    for direction, neighbor in neighbors.items()
                )
                if links:
                    links = f"  -> {links}"
                lines.append(
                    f"{marker}   {name} [{role}]  [{state}]{links}")
                continue
            name = self._display_text(session.get("name") or session["command"][0])
            cwd = self._display_text(session["cwd"])
            lines.append(f"{marker} {name}  [{state}]  {cwd}")
        if self.status:
            lines.extend(["", self._display_text(self.status)])
        lines.extend([
            "",
            "j/k move   Enter control attach   v view-only attach",
            "n new session   r refresh   x close session   q quit",
            "Attached: Ctrl+] detaches without closing the session.",
        ])
        self._write_terminal("\r\n".join(lines).encode("utf-8"))

    def _set_raw(self, enabled):
        fd = sys.stdin.fileno()
        if enabled:
            if self.original_terminal is None:
                self.original_terminal = termios.tcgetattr(fd)
            tty.setraw(fd)
            self._write_terminal(b"\x1b[?25l")
        elif self.original_terminal is not None:
            termios.tcsetattr(fd, termios.TCSADRAIN, self.original_terminal)
            self._write_terminal(b"\x1b[0m\x1b[?25h")

    def _prompt_command(self):
        self._set_raw(False)
        self._write_terminal(
            b"\r\nCommand (arguments split; no shell expansion): ")
        command_line = sys.stdin.readline().strip()
        if not command_line:
            self._set_raw(True)
            return
        command = shlex.split(command_line)
        if not command:
            self._set_raw(True)
            return

        created = self._request(
            "create",
            name=Path(command[0]).name,
            cwd=os.getcwd(),
            command=command,
        )
        self._refresh_sessions()
        self._set_raw(True)
        self._attach(created["session"]["id"], "control")

    def _take_frames(self):
        messages = []
        while b"\n" in self.buffer:
            line, _, remainder = self.buffer.partition(b"\n")
            self.buffer[:] = remainder
            if len(line) > MAX_FRAME_BYTES:
                raise RuntimeError(
                    "terminal session response exceeded the frame limit")
            message = json.loads(line.decode("utf-8"))
            if not isinstance(message, dict):
                raise RuntimeError(
                    "terminal session runtime returned an invalid frame")
            messages.append(message)
        if len(self.buffer) > MAX_FRAME_BYTES:
            raise RuntimeError("terminal session response exceeded the frame limit")
        return messages

    def _handle_attached_message(self, message):
        event = message.get("event")
        if event in ("history", "output"):
            try:
                data = base64.b64decode(message["data"], validate=True)
            except (KeyError, ValueError) as error:
                raise RuntimeError(
                    "terminal session sent invalid output data") from error
            self._write_terminal(data)
        elif event == "exit":
            self._write_terminal(
                f"\r\n[process exited with status "
                f"{message.get('returncode')}]\r\n".encode("utf-8"))
            return True
        elif event == "history_unavailable":
            self._write_terminal(
                b"\r\n[session output history is unavailable]\r\n")
        return False

    def _consume_attached_frames(self, messages):
        for message in messages:
            if message.get("id") is None and self._handle_attached_message(message):
                return True
        return False

    def _send_input(self, session_id, data):
        if data:
            self.socket.sendall(encode_frame({
                "id": self._next_id(),
                "op": "input",
                "session_id": session_id,
                "data": base64.b64encode(data).decode("ascii"),
            }))

    def _send_resize(self, session_id):
        size = os.get_terminal_size(sys.stdout.fileno())
        self.socket.sendall(encode_frame({
            "id": self._next_id(),
            "op": "resize",
            "session_id": session_id,
            "rows": max(1, min(size.lines, 500)),
            "columns": max(1, min(size.columns, 500)),
        }))

    def _attach(self, session_id, mode):
        response = self._request(
            "attach", session_id=session_id, mode=mode)
        self._write_terminal(
            b"\x1b[H\x1b[2JAttached to session. "
            b"Ctrl+] detaches; the session keeps running.\r\n")
        if mode == "control":
            self._send_resize(session_id)

        queued = self.pending
        self.pending = []
        for message in queued:
            self._handle_attached_message(message)
        if self._consume_attached_frames(self._take_frames()):
            return
        if response.get("history_bytes", 0) == 0:
            self._write_terminal(b"\r\n")

        try:
            while True:
                readable, _, _ = select.select(
                    [sys.stdin.fileno(), self.socket], [], [], 0.1)
                if self.resize_pending:
                    self.resize_pending = False
                    if mode == "control":
                        self._send_resize(session_id)
                if self.socket in readable:
                    data = self.socket.recv(65536)
                    if not data:
                        raise RuntimeError(
                            "terminal session runtime disconnected")
                    self.buffer.extend(data)
                    if self._consume_attached_frames(self._take_frames()):
                        return
                if sys.stdin.fileno() in readable:
                    data = os.read(sys.stdin.fileno(), 4096)
                    if not data:
                        return
                    detach_at = data.find(b"\x1d")
                    if detach_at >= 0:
                        if mode == "control" and detach_at:
                            self._send_input(session_id, data[:detach_at])
                        self._request("detach")
                        queued = self.pending
                        self.pending = []
                        for message in queued:
                            self._handle_attached_message(message)
                        return
                    if mode == "control":
                        self._send_input(session_id, data)
        finally:
            self._write_terminal(
                b"\x1b[0m\x1b[?25h\x1b[?1049l\x1b[?1049h\x1b[?25l")

    def run(self):
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise RuntimeError(
                "interactive TUI requires a terminal on stdin and stdout")
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.connect(str(self.socket_path))
        old_winch = signal.getsignal(signal.SIGWINCH)
        signal.signal(
            signal.SIGWINCH,
            lambda *_: setattr(self, "resize_pending", True))
        self._write_terminal(b"\x1b[?1049h")
        try:
            self._set_raw(True)
            self._refresh_sessions()
            while True:
                self._draw_session_list()
                readable, _, _ = select.select(
                    [sys.stdin.fileno(), self.socket], [], [], 0.1)
                if self.resize_pending:
                    self.resize_pending = False
                    self._draw_session_list()
                if not readable:
                    continue
                if self.socket in readable:
                    data = self.socket.recv(65536)
                    if not data:
                        raise RuntimeError(
                            "terminal session runtime disconnected")
                    self.buffer.extend(data)
                    self._take_frames()
                if sys.stdin.fileno() not in readable:
                    continue
                key = os.read(sys.stdin.fileno(), 1)
                if not key:
                    break
                if self.confirm_close_id is not None:
                    session_id = self.confirm_close_id
                    self.confirm_close_id = None
                    if key in (b"y", b"Y"):
                        try:
                            self._request("close", session_id=session_id)
                            self.status = "Session closed."
                            self._refresh_sessions()
                        except RuntimeError as error:
                            self.status = str(error)
                    else:
                        self.status = "Close cancelled."
                    continue
                if key in (b"q", b"Q"):
                    break
                if key in (b"k", b"K") and self.entries:
                    self.selection = max(0, self.selection - 1)
                    self.status = ""
                elif key in (b"j", b"J") and self.entries:
                    self.selection = min(
                        len(self.entries) - 1, self.selection + 1)
                    self.status = ""
                elif key in (b"x", b"X") and self.entries:
                    session = self.entries[self.selection]["session"]
                    name = self._display_text(
                        session.get("name") or session["command"][0])
                    self.confirm_close_id = session["id"]
                    self.status = (
                        f"Close {name}? Press y to terminate; any other key "
                        "cancels.")
                elif key in (b"\r", b"\n", b"v", b"V") and self.entries:
                    session = self.entries[self.selection]["session"]
                    if session["running"]:
                        mode = ("read_only" if key in (b"v", b"V")
                                else "control")
                        try:
                            self._attach(session["id"], mode)
                            self.status = ""
                        except RuntimeError as error:
                            self.status = str(error)
                    self._refresh_sessions()
                elif key in (b"r", b"R"):
                    try:
                        self._refresh_sessions()
                        self.status = "Workspace list refreshed."
                    except RuntimeError as error:
                        self.status = str(error)
                elif key in (b"n", b"N"):
                    try:
                        self._prompt_command()
                        self.status = ""
                    except (OSError, RuntimeError, ValueError) as error:
                        self.status = str(error)
                        self._set_raw(True)
                    self._refresh_sessions()
        finally:
            self._set_raw(False)
            self._write_terminal(b"\x1b[?1049l")
            signal.signal(signal.SIGWINCH, old_winch)
            self.socket.close()


def main():
    parser = argparse.ArgumentParser(
        description="Interactive TUI client for persistent terminal sessions")
    parser.add_argument(
        "--socket",
        type=Path,
        default=safe_runtime_directory() / "terminal.sock")
    args = parser.parse_args()
    try:
        TerminalSessionTui(args.socket).run()
    except (OSError, RuntimeError, json.JSONDecodeError,
            UnicodeDecodeError) as error:
        parser.exit(1, f"terminal session TUI: {error}\n")


if __name__ == "__main__":
    main()
