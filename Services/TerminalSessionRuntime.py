#!/usr/bin/env python3

import argparse
import asyncio
import base64
import binascii
import fcntl
import json
import os
import pty
import signal
import socket
import struct
import stat
import subprocess
import sys
import tempfile
import termios
import uuid
from pathlib import Path


MAX_FRAME_BYTES = 1_048_576
MAX_INPUT_BYTES = 65_536
MAX_COMMAND_ARGS = 128
MAX_ARGUMENT_LENGTH = 4096
MAX_SESSIONS = 64
PTY_READ_BYTES = 16_384
CLIENT_QUEUE_SIZE = 256
DEFAULT_REPLAY_LIMIT = 256 * 1024 * 1024
TERMINAL_CONTEXT_PREFIXES = ("KITTY_", "WEZTERM_", "GHOSTTY_")
TERMINAL_CONTEXT_VARIABLES = (
    "TMUX",
    "TMUX_PANE",
    "TMUX_PLUGIN_MANAGER_PATH",
    "ALACRITTY_SOCKET",
    "TERM_PROGRAM_VERSION",
)
_spawned_runtime_processes = []


class ProtocolError(Exception):
    pass


def encode_frame(message):
    return (json.dumps(message, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")


def safe_runtime_directory():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR")
    if runtime_dir:
        return Path(runtime_dir) / "myquickshell"
    return Path.home() / ".cache" / "myquickshell" / "runtime"


class TerminalSession:
    def __init__(
            self, server, name, command, cwd, environment, rows, columns,
            pixel_width, pixel_height):
        self.server = server
        self.id = str(uuid.uuid4())
        self.name = name
        self.command = command
        self.cwd = cwd
        self.pid = None
        self.master_fd = None
        self.returncode = None
        self.output_log = tempfile.TemporaryFile(mode="w+b", dir=server.runtime_dir)
        self.output_size = 0
        self.history_available = True
        self.replay_limit = server.replay_limit
        self.pending_replays = 0
        self.clients = set()
        self.controller = None
        self._closed = False
        self._exit_notified = False

        child_pid, master_fd = pty.fork()
        if child_pid == 0:
            try:
                signal.signal(signal.SIGPIPE, signal.SIG_DFL)
                os.chdir(cwd)
                child_environment = os.environ.copy()
                for key in tuple(child_environment):
                    if (key in TERMINAL_CONTEXT_VARIABLES
                            or key.startswith(TERMINAL_CONTEXT_PREFIXES)):
                        child_environment.pop(key, None)
                child_environment["TERM"] = "xterm-ghostty"
                child_environment["COLORTERM"] = "truecolor"
                child_environment["TERM_PROGRAM"] = "ghostty"
                child_environment.update(environment)
                child_environment["WEZTERM_SHELL_SKIP_ALL"] = "1"
                os.execvpe(command[0], command, child_environment)
            except BaseException as error:
                os.write(2, f"terminal session exec failed: {error}\n".encode())
                os._exit(127)

        self.pid = child_pid
        self.master_fd = master_fd
        os.set_blocking(master_fd, False)
        fcntl.ioctl(
            master_fd,
            termios.TIOCSWINSZ,
            struct.pack("HHHH", rows, columns, pixel_width, pixel_height),
        )
        self.server.loop.add_reader(master_fd, self._read_pty)
        self._wait_task = asyncio.create_task(self._wait_for_exit())

    def summary(self):
        return {
            "id": self.id,
            "name": self.name,
            "command": self.command,
            "cwd": self.cwd,
            "pid": self.pid,
            "running": self.returncode is None,
            "returncode": self.returncode,
            "rows": self.rows,
            "columns": self.columns,
            "pixel_width": self.pixel_width,
            "pixel_height": self.pixel_height,
            "history_available": self.history_available,
        }

    @property
    def rows(self):
        return self._rows

    @property
    def columns(self):
        return self._columns

    def set_size(self, rows, columns, pixel_width, pixel_height):
        self._rows = rows
        self._columns = columns
        self.pixel_width = pixel_width
        self.pixel_height = pixel_height

    def _read_pty(self):
        if self.master_fd is None:
            return
        while True:
            try:
                data = os.read(self.master_fd, PTY_READ_BYTES)
            except BlockingIOError:
                return
            except OSError:
                self._finish_if_exited()
                return
            if not data:
                self._finish_if_exited()
                return

            if self.history_available:
                if self.output_size + len(data) <= self.replay_limit:
                    self.output_log.write(data)
                    self.output_log.flush()
                    self.output_size += len(data)
                else:
                    self.history_available = False
                    self._close_output_log_if_unused()
                    for client in tuple(self.clients):
                        client.enqueue({
                            "event": "history_unavailable",
                            "reason": "session replay limit exceeded",
                        })
            event = {
                "event": "output",
                "data": base64.b64encode(data).decode("ascii"),
            }
            for client in tuple(self.clients):
                client.enqueue(event)

    async def _wait_for_exit(self):
        while self.returncode is None:
            try:
                waited_pid, status = os.waitpid(self.pid, os.WNOHANG)
            except ChildProcessError:
                return
            if waited_pid == self.pid:
                self._read_pty()
                if os.WIFEXITED(status):
                    self.returncode = os.WEXITSTATUS(status)
                elif os.WIFSIGNALED(status):
                    self.returncode = -os.WTERMSIG(status)
                self._finish_if_exited()
                return
            await asyncio.sleep(0.05)

    def _finish_if_exited(self):
        if self.master_fd is not None:
            self.server.loop.remove_reader(self.master_fd)
            try:
                os.close(self.master_fd)
            except OSError:
                pass
            self.master_fd = None
        if self.returncode is not None and not self._exit_notified:
            self._exit_notified = True
            for client in tuple(self.clients):
                client.enqueue({
                    "event": "exit",
                    "returncode": self.returncode,
                })

    async def close(self):
        if self._closed:
            return
        self._closed = True
        if self.returncode is None:
            try:
                os.killpg(self.pid, signal.SIGHUP)
            except ProcessLookupError:
                pass
            try:
                await asyncio.wait_for(asyncio.shield(self._wait_task), timeout=1.0)
            except asyncio.TimeoutError:
                try:
                    os.killpg(self.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                await self._wait_task
        self._finish_if_exited()
        for client in tuple(self.clients):
            client.detach()
        self.server.sessions.pop(self.id, None)
        for workspace_id, workspace in tuple(self.server.workspaces.items()):
            workspace.panes = [
                pane for pane in workspace.panes
                if pane["session_id"] != self.id
            ]
            if len(workspace.panes) < 2:
                self.server.workspaces.pop(workspace_id, None)
            else:
                workspace.refresh_neighbors()
        self._close_output_log_if_unused()

    def replay_chunk(self, offset, end):
        length = min(PTY_READ_BYTES, end - offset)
        return os.pread(self.output_log.fileno(), length, offset)

    def finish_replay(self):
        self.pending_replays = max(0, self.pending_replays - 1)
        self._close_output_log_if_unused()

    def _close_output_log_if_unused(self):
        if ((self._closed or not self.history_available)
                and self.pending_replays == 0
                and not self.output_log.closed):
            self.output_log.close()


class Client:
    def __init__(self, server, writer):
        self.server = server
        self.writer = writer
        self.queue = asyncio.Queue(maxsize=CLIENT_QUEUE_SIZE)
        self.session = None
        self.mode = None
        self.replay_end = 0
        self.pending_replay_session = None
        self.sender_task = asyncio.create_task(self._send_loop())
        self.closed = False
        self.server.clients.add(self)

    def enqueue(self, message):
        if self.closed:
            return
        try:
            self.queue.put_nowait(message)
        except asyncio.QueueFull:
            asyncio.create_task(self.close())

    async def _write(self, message):
        self.writer.write(encode_frame(message))
        await self.writer.drain()

    async def _send_loop(self):
        try:
            while not self.closed:
                message = await self.queue.get()
                if message is None:
                    break
                replay_session = (
                    self.pending_replay_session
                    if message.get("event") == "attached"
                    else None)
                await self._write(message)

                if replay_session is not None:
                    try:
                        offset = 0
                        while offset < self.replay_end and not self.closed:
                            chunk = replay_session.replay_chunk(
                                offset, self.replay_end)
                            if not chunk:
                                break
                            await self._write({
                                "event": "history",
                                "data": base64.b64encode(chunk).decode("ascii"),
                            })
                            offset += len(chunk)
                    finally:
                        self._release_replay()
        except (ConnectionError, asyncio.CancelledError):
            pass
        finally:
            if not self.closed:
                await self.close()

    def detach(self):
        if self.session is not None:
            self.session.clients.discard(self)
            if self.session.controller is self:
                self.session.controller = None
            self.session = None
            self.mode = None

    def _release_replay(self):
        if self.pending_replay_session is not None:
            self.pending_replay_session.finish_replay()
            self.pending_replay_session = None

    async def close(self):
        if self.closed:
            return
        self.closed = True
        self.detach()
        self._release_replay()
        self.server.clients.discard(self)
        try:
            self.queue.put_nowait(None)
        except asyncio.QueueFull:
            pass
        if self.sender_task is not asyncio.current_task():
            self.sender_task.cancel()
        self.writer.close()
        try:
            await self.writer.wait_closed()
        except (ConnectionError, BrokenPipeError):
            pass


class TerminalWorkspace:
    def __init__(self, key, definition_fingerprint, name, layout, panes):
        self.id = str(uuid.uuid4())
        self.key = key
        self.definition_fingerprint = definition_fingerprint
        self.name = name
        self.layout = layout
        self.panes = panes

    def summary(self):
        return {
            "id": self.id,
            "name": self.name,
            "layout": self.layout,
            "panes": self.panes,
        }

    def refresh_neighbors(self):
        before, after = (
            ("up", "down") if self.layout["axis"] == "y"
            else ("left", "right")
        )
        for index, pane in enumerate(self.panes):
            pane["neighbors"] = {}
            if index > 0:
                pane["neighbors"][before] = self.panes[index - 1]["id"]
            if index + 1 < len(self.panes):
                pane["neighbors"][after] = self.panes[index + 1]["id"]


class TerminalSessionServer:
    def __init__(self, socket_path, replay_limit=DEFAULT_REPLAY_LIMIT):
        self.socket_path = Path(socket_path)
        self.runtime_dir = self.socket_path.parent
        self.replay_limit = replay_limit
        self.loop = asyncio.get_running_loop()
        self.sessions = {}
        self.workspaces = {}
        self.clients = set()
        self.server = None
        self._socket_identity = None
        self._stopping = False
        self.stopped_event = asyncio.Event()

    async def start(self):
        self.runtime_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
        directory_stat = self.runtime_dir.lstat()
        if (not stat.S_ISDIR(directory_stat.st_mode)
                or directory_stat.st_uid != os.getuid()):
            raise RuntimeError("runtime directory must be owned by the current user")
        os.chmod(self.runtime_dir, 0o700)

        try:
            socket_stat = self.socket_path.lstat()
        except FileNotFoundError:
            socket_stat = None
        if socket_stat is not None:
            if not stat_is_socket(socket_stat.st_mode) or socket_stat.st_uid != os.getuid():
                raise RuntimeError("refusing to replace an unexpected runtime socket path")
            probe = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                probe.connect(str(self.socket_path))
            except OSError:
                self.socket_path.unlink()
            else:
                raise RuntimeError("terminal session runtime is already running")
            finally:
                probe.close()

        self.server = await asyncio.start_unix_server(
            self._handle_client,
            path=str(self.socket_path),
            limit=MAX_FRAME_BYTES,
        )
        os.chmod(self.socket_path, 0o600)
        socket_stat = self.socket_path.lstat()
        self._socket_identity = (socket_stat.st_dev, socket_stat.st_ino)

    async def _handle_client(self, reader, writer):
        peer_socket = writer.get_extra_info("socket")
        if peer_socket is None or not self._same_user(peer_socket):
            writer.close()
            await writer.wait_closed()
            return

        client = Client(self, writer)
        try:
            while not self._stopping:
                try:
                    line = await reader.readline()
                except (ValueError, asyncio.LimitOverrunError):
                    client.enqueue({"ok": False, "error": "request frame too large"})
                    break
                if not line:
                    break
                if len(line) > MAX_FRAME_BYTES:
                    client.enqueue({"ok": False, "error": "request frame too large"})
                    break
                request = {}
                try:
                    request = json.loads(line)
                    if not isinstance(request, dict):
                        raise ProtocolError("request must be an object")
                    await self._dispatch(client, request)
                except (json.JSONDecodeError, UnicodeDecodeError, ProtocolError, OSError, ValueError) as error:
                    client.enqueue({
                        "id": request.get("id") if isinstance(request, dict) else None,
                        "ok": False,
                        "error": str(error),
                    })
        finally:
            await client.close()

    @staticmethod
    def _same_user(peer_socket):
        if not hasattr(socket, "SO_PEERCRED"):
            return False
        try:
            credentials = peer_socket.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12)
        except OSError:
            return False
        _, user_id, _ = struct.unpack("3i", credentials)
        return user_id == os.getuid()

    async def _dispatch(self, client, request):
        request_id = request.get("id")
        operation = request.get("op")
        if not isinstance(request_id, (int, str)) or not isinstance(operation, str):
            raise ProtocolError("request requires an id and operation")

        if operation == "ping":
            client.enqueue({"id": request_id, "ok": True, "protocol": 1})
        elif operation == "list":
            client.enqueue({
                "id": request_id,
                "ok": True,
                "sessions": [session.summary() for session in self.sessions.values()],
            })
        elif operation == "list_workspaces":
            client.enqueue({
                "id": request_id,
                "ok": True,
                "workspaces": [
                    workspace.summary()
                    for workspace in self.workspaces.values()
                ],
            })
        elif operation == "create":
            await self._create(client, request_id, request)
        elif operation == "create_workspace":
            await self._create_workspace(client, request_id, request)
        elif operation == "set_workspace_ratio":
            self._set_workspace_ratio(client, request_id, request)
        elif operation == "attach":
            self._attach(client, request_id, request)
        elif operation == "input":
            await self._input(client, request_id, request)
        elif operation == "resize":
            self._resize(client, request_id, request)
        elif operation == "detach":
            client.detach()
            client.enqueue({"id": request_id, "ok": True})
        elif operation == "close":
            session = self._get_session(request)
            await session.close()
            client.enqueue({"id": request_id, "ok": True})
        elif operation == "shutdown":
            client.enqueue({"id": request_id, "ok": True})
            self.loop.call_soon(asyncio.create_task, self.stop())
        else:
            raise ProtocolError("unknown operation")

    async def _create(self, client, request_id, request):
        session = self._new_session(request)
        client.enqueue({
            "id": request_id,
            "ok": True,
            "session": session.summary(),
        })

    def _new_session(self, request):
        if len(self.sessions) >= MAX_SESSIONS:
            raise ProtocolError("session limit reached")
        command = request.get("command")
        if (not isinstance(command, list) or not command
                or len(command) > MAX_COMMAND_ARGS
                or any(not isinstance(part, str) or not part or len(part) > MAX_ARGUMENT_LENGTH
                       for part in command)):
            raise ProtocolError("command must be a non-empty array of bounded strings")
        name = request.get("name", "")
        if not isinstance(name, str) or len(name) > 128:
            raise ProtocolError("session name must be a string of at most 128 characters")
        cwd = request.get("cwd", os.getcwd())
        if not isinstance(cwd, str):
            raise ProtocolError("working directory must be a string")
        cwd = str(Path(cwd).expanduser().resolve(strict=True))
        if not os.path.isdir(cwd):
            raise ProtocolError("working directory must be a directory")
        environment = request.get("environment", {})
        if (not isinstance(environment, dict) or len(environment) > 128
                or any(not isinstance(key, str) or not key or "=" in key
                       or not isinstance(value, str) or len(key) > 256 or len(value) > 4096
                       for key, value in environment.items())):
            raise ProtocolError("environment must be a bounded string map")
        rows = bounded_dimension(request.get("rows", 24), "rows")
        columns = bounded_dimension(request.get("columns", 80), "columns")
        pixel_width = bounded_pixel_dimension(
            request.get("pixel_width", columns * 9), "pixel_width")
        pixel_height = bounded_pixel_dimension(
            request.get("pixel_height", rows * 18), "pixel_height")

        session = TerminalSession(
            self, name, command, cwd, environment, rows, columns,
            pixel_width, pixel_height)
        session.set_size(rows, columns, pixel_width, pixel_height)
        self.sessions[session.id] = session
        return session

    async def _create_workspace(self, client, request_id, request):
        definition = request.get("workspace")
        if not isinstance(definition, dict):
            raise ProtocolError("workspace must be an object")
        name = definition.get("name", "")
        if not isinstance(name, str) or not name or len(name) > 128:
            raise ProtocolError(
                "workspace name must be a non-empty string of at most 128 characters")
        key = definition.get("key", "")
        if not isinstance(key, str) or len(key) > 256:
            raise ProtocolError("workspace key must be a string of at most 256 characters")
        layout = definition.get("layout")
        if not isinstance(layout, dict) or layout.get("type") != "split":
            raise ProtocolError("workspace layout must be a split")
        axis = layout.get("axis")
        if axis not in ("x", "y"):
            raise ProtocolError(
                "workspace split axis must be x or y")
        ratio = bounded_split_ratio(layout.get("ratio"))
        pane_definitions = definition.get("panes")
        if (not isinstance(pane_definitions, list)
                or not 2 <= len(pane_definitions) <= 16):
            raise ProtocolError("workspace must contain between 2 and 16 panes")
        definition_fingerprint = json.dumps(
            definition, sort_keys=True, separators=(",", ":"))
        if key:
            existing = next(
                (workspace for workspace in self.workspaces.values()
                 if workspace.key == key),
                None,
            )
            if existing is not None:
                if existing.definition_fingerprint != definition_fingerprint:
                    raise ProtocolError(
                        "workspace key already exists with a different definition")
                client.enqueue({
                    "id": request_id,
                    "ok": True,
                    "workspace": existing.summary(),
                })
                return

        panes = []
        created_sessions = []
        try:
            for pane_definition in pane_definitions:
                if not isinstance(pane_definition, dict):
                    raise ProtocolError("each workspace pane must be an object")
                role = pane_definition.get("role", "")
                pane_name = pane_definition.get("name", "")
                if (not isinstance(role, str) or not role or len(role) > 64
                        or not isinstance(pane_name, str)
                        or len(pane_name) > 128):
                    raise ProtocolError(
                        "workspace pane role and name must be bounded strings")
                session = self._new_session({
                    "name": pane_name,
                    "cwd": pane_definition.get(
                        "cwd", definition.get("cwd", os.getcwd())),
                    "command": pane_definition.get("command"),
                    "environment": pane_definition.get("environment", {}),
                    "rows": pane_definition.get("rows", 24),
                    "columns": pane_definition.get("columns", 80),
                })
                created_sessions.append(session)
                panes.append({
                    "id": str(uuid.uuid4()),
                    "role": role,
                    "name": pane_name,
                    "session_id": session.id,
                    "neighbors": {},
                })
            workspace = TerminalWorkspace(
                key,
                definition_fingerprint,
                name,
                {"type": "split", "axis": axis, "ratio": ratio},
                panes,
            )
            workspace.refresh_neighbors()
            self.workspaces[workspace.id] = workspace
        except Exception:
            await asyncio.gather(
                *(session.close() for session in created_sessions),
                return_exceptions=True,
            )
            raise

        client.enqueue({
            "id": request_id,
            "ok": True,
            "workspace": workspace.summary(),
        })

    def _get_session(self, request):
        session_id = request.get("session_id")
        if not isinstance(session_id, str):
            raise ProtocolError("session_id must be a string")
        session = self.sessions.get(session_id)
        if session is None:
            raise ProtocolError("session not found")
        return session

    def _get_workspace(self, request):
        workspace_id = request.get("workspace_id")
        if not isinstance(workspace_id, str):
            raise ProtocolError("workspace_id must be a string")
        for workspace in self.workspaces.values():
            if workspace.id == workspace_id:
                return workspace
        raise ProtocolError("workspace not found")

    def _set_workspace_ratio(self, client, request_id, request):
        workspace = self._get_workspace(request)
        ratio = bounded_split_ratio(request.get("ratio"))
        workspace.layout["ratio"] = ratio
        client.enqueue({
            "id": request_id,
            "ok": True,
            "workspace": workspace.summary(),
        })

    def _attach(self, client, request_id, request):
        session = self._get_session(request)
        if client.pending_replay_session is not None:
            raise ProtocolError("previous attachment replay is still in progress")
        mode = request.get("mode", "control")
        if mode not in ("control", "read_only"):
            raise ProtocolError("attach mode must be control or read_only")
        if mode == "control" and session.controller not in (None, client):
            raise ProtocolError("session already has a controlling client")
        if not session.history_available:
            raise ProtocolError("session replay history is unavailable")
        client.detach()
        client.session = session
        client.mode = mode
        client.replay_end = session.output_size
        client.pending_replay_session = session
        session.pending_replays += 1
        session.clients.add(client)
        if mode == "control":
            session.controller = client
        client.enqueue({
            "id": request_id,
            "ok": True,
            "event": "attached",
            "mode": mode,
            "session": session.summary(),
            "history_bytes": session.output_size,
        })

    async def _input(self, client, request_id, request):
        session = self._get_session(request)
        if client.session is not session or session.controller is not client:
            raise ProtocolError("input requires the controlling attachment")
        encoded = request.get("data")
        if not isinstance(encoded, str):
            raise ProtocolError("input data must be base64 text")
        try:
            data = base64.b64decode(encoded, validate=True)
        except (binascii.Error, ValueError) as error:
            raise ProtocolError("input data is not valid base64") from error
        if len(data) > MAX_INPUT_BYTES:
            raise ProtocolError("input frame exceeds the limit")
        if session.master_fd is None:
            raise ProtocolError("session process has exited")
        await await_write_fd(self.loop, session.master_fd, data)
        client.enqueue({"id": request_id, "ok": True})

    def _resize(self, client, request_id, request):
        session = self._get_session(request)
        if client.session is not session or session.controller is not client:
            raise ProtocolError("resize requires the controlling attachment")
        rows = bounded_dimension(request.get("rows"), "rows")
        columns = bounded_dimension(request.get("columns"), "columns")
        pixel_width = bounded_pixel_dimension(
            request.get("pixel_width", session.pixel_width), "pixel_width")
        pixel_height = bounded_pixel_dimension(
            request.get("pixel_height", session.pixel_height), "pixel_height")
        if session.master_fd is not None:
            fcntl.ioctl(
                session.master_fd,
                termios.TIOCSWINSZ,
                struct.pack("HHHH", rows, columns, pixel_width, pixel_height),
            )
        session.set_size(rows, columns, pixel_width, pixel_height)
        client.enqueue({
            "id": request_id,
            "ok": True,
            "rows": rows,
            "columns": columns,
            "pixel_width": pixel_width,
            "pixel_height": pixel_height,
        })

    async def stop(self):
        if self._stopping:
            return
        self._stopping = True
        if self.server is not None:
            self.server.close()
        await asyncio.gather(
            *(session.close() for session in tuple(self.sessions.values())),
            return_exceptions=False,
        )
        self.workspaces.clear()
        await asyncio.gather(
            *(client.close() for client in tuple(self.clients)),
            return_exceptions=False,
        )
        if self.server is not None:
            await self.server.wait_closed()
        try:
            socket_stat = self.socket_path.lstat()
        except FileNotFoundError:
            socket_stat = None
        if socket_stat is not None and self._socket_identity == (
                socket_stat.st_dev, socket_stat.st_ino):
            self.socket_path.unlink()
        self.stopped_event.set()


def stat_is_socket(mode):
    return stat.S_ISSOCK(mode)


def bounded_dimension(value, name):
    if not isinstance(value, int) or isinstance(value, bool) or not 1 <= value <= 500:
        raise ProtocolError(f"{name} must be an integer from 1 to 500")
    return value


def bounded_pixel_dimension(value, name):
    if (not isinstance(value, int) or isinstance(value, bool)
            or not 1 <= value <= 65_535):
        raise ProtocolError(f"{name} must be an integer from 1 to 65535")
    return value


def bounded_split_ratio(value):
    if (isinstance(value, bool) or not isinstance(value, (int, float))
            or not 0.1 <= value <= 0.9):
        raise ProtocolError("split ratio must be a number from 0.1 to 0.9")
    return float(value)


async def await_write_fd(loop, fd, data):
    view = memoryview(data)
    while view:
        try:
            written = os.write(fd, view)
            if written <= 0:
                raise OSError("PTY accepted no input bytes")
            view = view[written:]
        except BlockingIOError:
            ready = loop.create_future()
            loop.add_writer(fd, ready.set_result, None)
            try:
                await ready
            finally:
                loop.remove_writer(fd)


async def request(socket_path, message):
    reader, writer = await asyncio.open_unix_connection(
        str(socket_path), limit=MAX_FRAME_BYTES)
    try:
        writer.write(encode_frame(message))
        await writer.drain()
        line = await reader.readline()
        if not line:
            raise RuntimeError(
                "terminal session runtime closed without a response")
        response = json.loads(line)
        if not response.get("ok"):
            raise RuntimeError(
                response.get("error", "terminal session request failed"))
        return response
    finally:
        writer.close()
        try:
            await writer.wait_closed()
        except (ConnectionError, BrokenPipeError):
            pass


async def ensure_runtime(socket_path):
    socket_path = Path(socket_path)
    runtime_dir = socket_path.parent
    runtime_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory_stat = runtime_dir.lstat()
    if (not stat.S_ISDIR(directory_stat.st_mode)
            or directory_stat.st_uid != os.getuid()):
        raise RuntimeError("runtime directory must be owned by the current user")
    os.chmod(runtime_dir, 0o700)

    lock_fd = os.open(runtime_dir / "terminal-runtime.lock",
                      os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX)
        try:
            await asyncio.wait_for(request(socket_path, {
                "id": 1, "op": "ping",
            }), timeout=0.5)
            return
        except (OSError, RuntimeError, asyncio.TimeoutError,
                json.JSONDecodeError):
            pass

        log_path = runtime_dir / "terminal-runtime.log"
        with log_path.open("wb") as log_file:
            process = subprocess.Popen(
                [
                    sys.executable,
                    "-u",
                    str(Path(__file__).resolve()),
                    "--socket",
                    str(socket_path),
                    "serve",
                ],
                stdin=subprocess.DEVNULL,
                stdout=log_file,
                stderr=subprocess.STDOUT,
                start_new_session=True,
                close_fds=True,
            )
            _spawned_runtime_processes.append(process)

        deadline = asyncio.get_running_loop().time() + 5.0
        while asyncio.get_running_loop().time() < deadline:
            try:
                await asyncio.wait_for(request(socket_path, {
                    "id": 1, "op": "ping",
                }), timeout=0.5)
                return
            except (OSError, RuntimeError, asyncio.TimeoutError,
                    json.JSONDecodeError):
                if process.poll() is not None:
                    break
                await asyncio.sleep(0.05)

        try:
            log_contents = log_path.read_text(
                encoding="utf-8", errors="replace").strip()
        except OSError:
            log_contents = ""
        detail = f": {log_contents}" if log_contents else ""
        raise RuntimeError(f"terminal session runtime failed to start{detail}")
    finally:
        fcntl.flock(lock_fd, fcntl.LOCK_UN)
        os.close(lock_fd)


async def run_cli(args):
    if args.operation == "serve":
        server = TerminalSessionServer(args.socket, args.replay_limit)
        await server.start()
        print(f"terminal session runtime listening on {args.socket}", flush=True)
        for sig in (signal.SIGINT, signal.SIGTERM):
            asyncio.get_running_loop().add_signal_handler(
                sig, lambda: asyncio.create_task(server.stop()))
        await server.stopped_event.wait()
        return
    if args.operation == "ensure":
        await ensure_runtime(args.socket)
        return
    if args.operation == "list":
        response = await request(args.socket, {"id": 1, "op": "list"})
        print(json.dumps(response["sessions"], indent=2))
    elif args.operation == "list-workspaces":
        response = await request(
            args.socket, {"id": 1, "op": "list_workspaces"})
        print(json.dumps(response["workspaces"], indent=2))
    elif args.operation == "new":
        command = args.command
        if command and command[0] == "--":
            command = command[1:]
        response = await request(args.socket, {
            "id": 1,
            "op": "create",
            "name": args.name,
            "cwd": args.cwd,
            "command": command,
        })
        print(json.dumps(response["session"], indent=2))
    elif args.operation == "workspace-create":
        try:
            workspace = json.loads(args.spec)
        except json.JSONDecodeError as error:
            raise RuntimeError(f"invalid workspace JSON: {error}") from error
        response = await request(args.socket, {
            "id": 1,
            "op": "create_workspace",
            "workspace": workspace,
        })
        print(json.dumps(response["workspace"], separators=(",", ":")))
    elif args.operation == "workspace-ratio":
        response = await request(args.socket, {
            "id": 1,
            "op": "set_workspace_ratio",
            "workspace_id": args.workspace_id,
            "ratio": args.ratio,
        })
        print(json.dumps(response["workspace"], separators=(",", ":")))
    elif args.operation == "close":
        await request(args.socket, {
            "id": 1, "op": "close", "session_id": args.session_id,
        })
    elif args.operation == "stop":
        if args.socket.exists():
            await request(args.socket, {"id": 1, "op": "shutdown"})


def main():
    parser = argparse.ArgumentParser(description="Persistent terminal PTY runtime")
    parser.add_argument("--socket", type=Path, default=safe_runtime_directory() / "terminal.sock")
    subparsers = parser.add_subparsers(dest="operation", required=True)
    serve_parser = subparsers.add_parser("serve")
    serve_parser.add_argument("--replay-limit", type=int, default=DEFAULT_REPLAY_LIMIT)
    subparsers.add_parser("ensure")
    subparsers.add_parser("list")
    subparsers.add_parser("list-workspaces")
    new_parser = subparsers.add_parser("new")
    new_parser.add_argument("--name", default="")
    new_parser.add_argument("--cwd", default=os.getcwd())
    new_parser.add_argument("command", nargs=argparse.REMAINDER)
    workspace_parser = subparsers.add_parser("workspace-create")
    workspace_parser.add_argument("--spec", required=True)
    ratio_parser = subparsers.add_parser("workspace-ratio")
    ratio_parser.add_argument("workspace_id")
    ratio_parser.add_argument("ratio", type=float)
    close_parser = subparsers.add_parser("close")
    close_parser.add_argument("session_id")
    subparsers.add_parser("stop")
    args = parser.parse_args()
    if args.operation == "serve" and args.replay_limit <= 0:
        parser.error("--replay-limit must be positive")
    try:
        asyncio.run(run_cli(args))
    except (OSError, RuntimeError) as error:
        parser.exit(1, f"terminal session runtime: {error}\n")


if __name__ == "__main__":
    main()
