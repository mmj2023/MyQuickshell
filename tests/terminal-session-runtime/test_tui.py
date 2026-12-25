import asyncio
import base64
import errno
import fcntl
import json
import os
import pty
import struct
import subprocess
import sys
import tempfile
import termios
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Services"))

import TerminalSessionRuntime as runtime


class TerminalSessionTuiTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.socket_path = Path(self.temporary_directory.name) / "terminal.sock"
        self.server = runtime.TerminalSessionServer(
            self.socket_path, replay_limit=1024 * 1024)
        await self.server.start()

    async def asyncTearDown(self):
        await self.server.stop()
        self.temporary_directory.cleanup()

    async def test_control_attach_resizes_and_detach_preserves_session(self):
        response = await runtime.request(self.socket_path, {
            "id": 1,
            "op": "create",
            "name": "tui-test",
            "command": [
                "/bin/sh",
                "-c",
                "printf 'TUI_ATTACH_READY\\r\\n'; "
                "IFS= read -r line; "
                "printf 'received:%s\\r\\n' \"$line\"; "
                "stty size; sleep 5",
            ],
        })
        session_id = response["session"]["id"]
        session = self.server.sessions[session_id]
        for _ in range(100):
            output = os.pread(
                session.output_log.fileno(), session.output_size, 0)
            if b"TUI_ATTACH_READY" in output:
                break
            await asyncio.sleep(0.02)
        self.assertIn(b"TUI_ATTACH_READY", output)

        master_fd, slave_fd = pty.openpty()
        fcntl.ioctl(
            slave_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 31, 101, 0, 0))
        environment = os.environ.copy()
        environment["TERM"] = "xterm-256color"
        process = subprocess.Popen(
            [
                sys.executable,
                str(ROOT / "Services" / "TerminalSessionTui.py"),
                "--socket",
                str(self.socket_path),
            ],
            stdin=slave_fd,
            stdout=slave_fd,
            stderr=slave_fd,
            env=environment,
            close_fds=True,
        )
        os.close(slave_fd)
        os.set_blocking(master_fd, False)
        terminal_output = bytearray()

        async def wait_for_output(expected, timeout=3):
            deadline = asyncio.get_running_loop().time() + timeout
            while expected not in terminal_output:
                if process.poll() is not None:
                    return False
                if asyncio.get_running_loop().time() >= deadline:
                    return False
                try:
                    data = os.read(master_fd, 65536)
                    terminal_output.extend(data)
                except BlockingIOError:
                    pass
                except OSError as error:
                    if error.errno != errno.EIO:
                        raise
                    return False
                await asyncio.sleep(0.01)
            return True

        try:
            self.assertTrue(await wait_for_output(b"tui-test"))
            os.write(master_fd, b"\r")
            self.assertTrue(await wait_for_output(b"TUI_ATTACH_READY"))
            os.write(master_fd, b"tui-input\n")
            self.assertTrue(await wait_for_output(b"received:tui-input"))
            self.assertTrue(await wait_for_output(b"31 101"))

            terminal_output.clear()
            os.write(master_fd, b"\x1d")
            self.assertTrue(await wait_for_output(
                b"MyQuickshell terminal workspaces"))
            self.assertIsNone(session.returncode)
            self.assertIsNone(session.controller)

            terminal_output.clear()
            os.write(master_fd, b"n")
            self.assertTrue(await wait_for_output(b"Command (arguments split"))
            os.write(
                master_fd,
                b"/bin/sh -c \"printf TUI_NEW_SESSION; sleep 5\"\r")
            self.assertTrue(await wait_for_output(b"TUI_NEW_SESSION"))
            new_session = None
            for _ in range(100):
                new_sessions = [
                    candidate for candidate in self.server.sessions.values()
                    if candidate.id != session_id
                ]
                if new_sessions:
                    new_session = new_sessions[0]
                    new_output = os.pread(
                        new_session.output_log.fileno(),
                        new_session.output_size,
                        0)
                    if b"TUI_NEW_SESSION" in new_output:
                        break
                await asyncio.sleep(0.01)
            self.assertIsNotNone(new_session)
            self.assertIn(b"TUI_NEW_SESSION", new_output)

            os.write(master_fd, b"\x1d")
            self.assertTrue(await wait_for_output(
                b"MyQuickshell terminal workspaces"))
            self.assertIsNone(new_session.returncode)

            terminal_output.clear()
            os.write(master_fd, b"j")
            os.write(master_fd, b"x")
            self.assertTrue(await wait_for_output(
                b"Press y to terminate"))
            os.write(master_fd, b"n")
            self.assertTrue(await wait_for_output(b"Close cancelled."))
            self.assertIsNone(new_session.returncode)

            terminal_output.clear()
            os.write(master_fd, b"x")
            self.assertTrue(await wait_for_output(
                b"Press y to terminate"))
            os.write(master_fd, b"y")
            self.assertTrue(await wait_for_output(b"Session closed."))
            for _ in range(100):
                if new_session.id not in self.server.sessions:
                    break
                await asyncio.sleep(0.01)
            self.assertNotIn(new_session.id, self.server.sessions)
            self.assertIsNotNone(new_session.returncode)

            os.write(master_fd, b"q")
            await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            self.assertEqual(process.returncode, 0)
            self.assertIsNone(session.returncode)
            self.assertIsNotNone(new_session.returncode)
        finally:
            if process.poll() is None:
                process.terminate()
                await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            os.close(master_fd)

    async def test_view_only_attach_coexists_with_controller(self):
        created = await runtime.request(self.socket_path, {
            "id": 1,
            "op": "create",
            "name": "tui-observer",
            "command": [
                "/bin/sh",
                "-c",
                "printf 'VIEW_ONLY_READY\\r\\n'; "
                "IFS= read -r line; "
                "printf 'received:%s\\r\\n' \"$line\"; sleep 5",
            ],
        })
        session_id = created["session"]["id"]
        session = self.server.sessions[session_id]
        for _ in range(100):
            output = os.pread(
                session.output_log.fileno(), session.output_size, 0)
            if b"VIEW_ONLY_READY" in output:
                break
            await asyncio.sleep(0.02)
        self.assertIn(b"VIEW_ONLY_READY", output)

        controller_reader, controller_writer = await asyncio.open_unix_connection(
            str(self.socket_path))
        controller_writer.write(runtime.encode_frame({
            "id": 2,
            "op": "attach",
            "session_id": session_id,
            "mode": "control",
        }))
        await controller_writer.drain()
        attached = json.loads(await asyncio.wait_for(
            controller_reader.readline(), timeout=3))
        self.assertTrue(attached["ok"])
        self.assertEqual(attached["event"], "attached")
        controller = session.controller
        self.assertIsNotNone(controller)
        replayed = 0
        while replayed < attached["history_bytes"]:
            history = json.loads(await asyncio.wait_for(
                controller_reader.readline(), timeout=3))
            self.assertEqual(history["event"], "history")
            replayed += len(base64.b64decode(history["data"], validate=True))

        master_fd, slave_fd = pty.openpty()
        process = subprocess.Popen(
            [
                sys.executable,
                str(ROOT / "Services" / "TerminalSessionTui.py"),
                "--socket",
                str(self.socket_path),
            ],
            stdin=slave_fd,
            stdout=slave_fd,
            stderr=slave_fd,
            env={**os.environ, "TERM": "xterm-256color"},
            close_fds=True,
        )
        os.close(slave_fd)
        os.set_blocking(master_fd, False)
        terminal_output = bytearray()

        async def wait_for_output(expected, timeout=3):
            deadline = asyncio.get_running_loop().time() + timeout
            while expected not in terminal_output:
                if process.poll() is not None:
                    return False
                if asyncio.get_running_loop().time() >= deadline:
                    return False
                try:
                    terminal_output.extend(os.read(master_fd, 65536))
                except BlockingIOError:
                    pass
                except OSError as error:
                    if error.errno != errno.EIO:
                        raise
                    return False
                await asyncio.sleep(0.01)
            return True

        try:
            self.assertTrue(await wait_for_output(b"tui-observer"))
            os.write(master_fd, b"v")
            self.assertTrue(
                await wait_for_output(b"VIEW_ONLY_READY"),
                terminal_output.decode(errors="replace"))
            os.write(master_fd, b"must-not-reach-session\n")
            await asyncio.sleep(0.1)
            self.assertNotIn(
                b"received:must-not-reach-session",
                os.pread(session.output_log.fileno(), session.output_size, 0))

            terminal_output.clear()
            os.write(master_fd, b"\x1d")
            self.assertTrue(await wait_for_output(
                b"MyQuickshell terminal workspaces"))
            self.assertIs(session.controller, controller)

            controller_writer.write(runtime.encode_frame({
                "id": 3,
                "op": "input",
                "session_id": session_id,
                "data": base64.b64encode(b"controller-input\n").decode("ascii"),
            }))
            await controller_writer.drain()
            got_input = False
            got_ack = False
            observed_output = bytearray()
            while not (got_input and got_ack):
                message = json.loads(await asyncio.wait_for(
                    controller_reader.readline(), timeout=3))
                if message.get("id") == 3:
                    got_ack = message.get("ok", False)
                elif message.get("event") == "output":
                    observed_output.extend(base64.b64decode(
                        message["data"], validate=True)
                    )
                    got_input = (
                        b"received:controller-input" in observed_output)
            self.assertTrue(got_input)
            self.assertTrue(got_ack)

            os.write(master_fd, b"q")
            await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            self.assertEqual(process.returncode, 0)
            self.assertIsNotNone(session.controller)
        finally:
            if process.poll() is None:
                process.terminate()
                await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            controller_writer.close()
            await controller_writer.wait_closed()
            os.close(master_fd)

    async def test_tui_lists_runtime_workspace_panes_and_attaches_selected_pane(self):
        workspace = await runtime.request(self.socket_path, {
            "id": 1,
            "op": "create_workspace",
            "workspace": {
                "name": "tui-workspace",
                "layout": {"type": "split", "axis": "y", "ratio": 0.68},
                "panes": [
                    {
                        "role": "status",
                        "name": "Workspace status",
                        "command": [
                            "/bin/sh", "-c",
                            "printf 'TUI_WORKSPACE_STATUS\\r\\n'; sleep 10",
                        ],
                    },
                    {
                        "role": "shell",
                        "name": "Workspace shell",
                        "command": [
                            "/bin/sh", "-c",
                            "printf 'TUI_WORKSPACE_SHELL_READY\\r\\n'; "
                            "IFS= read -r line; "
                            "printf 'received:%s\\r\\n' \"$line\"; sleep 10",
                        ],
                    },
                ],
            },
        })
        shell_session_id = workspace["workspace"]["panes"][1]["session_id"]
        shell_session = self.server.sessions[shell_session_id]

        master_fd, slave_fd = pty.openpty()
        fcntl.ioctl(
            slave_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 31, 101, 0, 0))
        process = subprocess.Popen(
            [
                sys.executable,
                str(ROOT / "Services" / "TerminalSessionTui.py"),
                "--socket",
                str(self.socket_path),
            ],
            stdin=slave_fd,
            stdout=slave_fd,
            stderr=slave_fd,
            env={**os.environ, "TERM": "xterm-256color"},
            close_fds=True,
        )
        os.close(slave_fd)
        os.set_blocking(master_fd, False)
        terminal_output = bytearray()

        async def wait_for_output(expected, timeout=3):
            deadline = asyncio.get_running_loop().time() + timeout
            while expected not in terminal_output:
                if process.poll() is not None:
                    return False
                if asyncio.get_running_loop().time() >= deadline:
                    return False
                try:
                    terminal_output.extend(os.read(master_fd, 65536))
                except BlockingIOError:
                    pass
                except OSError as error:
                    if error.errno != errno.EIO:
                        raise
                    return False
                await asyncio.sleep(0.01)
            return True

        try:
            self.assertTrue(await wait_for_output(b"Workspace: tui-workspace"))
            self.assertIn(b"Workspace status [status]", terminal_output)
            self.assertIn(b"Workspace shell [shell]", terminal_output)

            os.write(master_fd, b"j\r")
            self.assertTrue(await wait_for_output(
                b"TUI_WORKSPACE_SHELL_READY"))
            os.write(master_fd, b"workspace-input\n")
            self.assertTrue(await wait_for_output(
                b"received:workspace-input"))

            terminal_output.clear()
            os.write(master_fd, b"\x1d")
            self.assertTrue(await wait_for_output(
                b"MyQuickshell terminal workspaces"))
            self.assertIsNone(shell_session.returncode)
            self.assertIsNone(shell_session.controller)

            os.write(master_fd, b"q")
            await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            self.assertEqual(process.returncode, 0)
            self.assertIsNone(shell_session.returncode)
        finally:
            if process.poll() is None:
                process.terminate()
                await asyncio.wait_for(asyncio.to_thread(process.wait), timeout=3)
            os.close(master_fd)


if __name__ == "__main__":
    unittest.main()
