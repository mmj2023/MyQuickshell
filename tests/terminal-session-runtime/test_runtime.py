import asyncio
import base64
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Services"))

import TerminalSessionRuntime as runtime


class TerminalSessionRuntimeTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.socket_path = Path(self.temporary_directory.name) / "terminal.sock"
        self.server = runtime.TerminalSessionServer(
            self.socket_path, replay_limit=1024 * 1024)
        await self.server.start()

    async def asyncTearDown(self):
        await self.server.stop()
        self.temporary_directory.cleanup()

    async def connect(self):
        return await asyncio.open_unix_connection(str(self.socket_path))

    async def send_request(self, reader, writer, message):
        writer.write(runtime.encode_frame(message))
        await writer.drain()
        return json.loads(await asyncio.wait_for(reader.readline(), timeout=3))

    async def test_interactive_bash_loads_bashrc_and_history_write_succeeds(self):
        bashrc = Path(self.temporary_directory.name) / ".bashrc"
        bashrc.write_text(
            "printf 'MYQS_BASHRC_LOADED\\n'\n"
            "printf 'MYQS_CONTEXT:%s:%s:%s:%s:%s\\n' "
            "\"$TERM\" \"${TMUX-unset}\" \"${KITTY_PID-unset}\" "
            "\"${WEZTERM_SHELL_SKIP_ALL-unset}\" \"$TERM_PROGRAM\"\n"
            "PROMPT_COMMAND='history -a'\n",
            encoding="utf-8",
        )
        bash_profile = Path(self.temporary_directory.name) / ".bash_profile"
        bash_profile.write_text(
            '. "$HOME/.bashrc"\n'
            "printf 'MYQS_BASH_PROFILE_LOADED\\n'\n",
            encoding="utf-8",
        )
        history_file = Path(self.temporary_directory.name) / ".bash_history"
        history_file.write_text(
            "".join(f"echo historical-command-{index}\\n" for index in range(10000)),
            encoding="utf-8",
        )
        created_reader, created_writer = await self.connect()
        with patch.dict(runtime.os.environ, {
            "TERM": "tmux-256color",
            "TMUX": "/tmp/tmux-1000/default,1234,0",
            "TMUX_PANE": "%0",
            "KITTY_PID": "1234",
            "KITTY_WINDOW_ID": "1",
            "WEZTERM_PANE": "2",
        }):
            created = await self.send_request(created_reader, created_writer, {
                "id": 1,
                "op": "create",
                "name": "login-bash",
                "environment": {
                    "HOME": self.temporary_directory.name,
                    "HISTFILE": str(history_file),
                    "HISTSIZE": "10000",
                    "HISTFILESIZE": "10000",
                },
                "command": ["/usr/bin/bash", "--login", "-i"],
            })
        session_id = created["session"]["id"]

        controller_reader, controller_writer = await self.connect()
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

        controller_writer.write(runtime.encode_frame({
            "id": 3,
            "op": "input",
            "session_id": session_id,
            "data": base64.b64encode(
                b"history | sed -n '1{p;q;}'; "
                b"printf 'MYQS_SIGPIPE_PROBE_DONE\\n'; history -a; sleep 0.1\n"
            ).decode("ascii"),
        }))
        await controller_writer.drain()

        output = bytearray()
        deadline = asyncio.get_running_loop().time() + 0.5
        while asyncio.get_running_loop().time() < deadline:
            try:
                line = await asyncio.wait_for(
                    controller_reader.readline(), timeout=0.1)
            except asyncio.TimeoutError:
                continue
            message = json.loads(line)
            if message.get("id") == 3:
                self.assertTrue(message["ok"])
            elif message.get("event") in ("history", "output"):
                output.extend(
                    base64.b64decode(message["data"], validate=True))

        self.assertIn(b"MYQS_BASHRC_LOADED", output)
        self.assertIn(b"MYQS_BASH_PROFILE_LOADED", output)
        self.assertIn(b"MYQS_CONTEXT:xterm-ghostty:unset:unset:1:ghostty", output)
        self.assertIn(b"MYQS_SIGPIPE_PROBE_DONE", output)
        self.assertNotIn(b"history: write error: Broken pipe", output)

        controller_writer.close()
        await controller_writer.wait_closed()
        created_writer.close()
        await created_writer.wait_closed()

    async def test_workspace_owns_split_model_and_pane_adjacency(self):
        reader, writer = await self.connect()
        definition = {
            "key": "widget:system-info",
            "name": "system-info",
            "cwd": self.temporary_directory.name,
            "layout": {"type": "split", "axis": "y", "ratio": 0.68},
            "panes": [
                {
                    "role": "system-info",
                    "name": "Fastfetch",
                    "command": ["/bin/sh", "-c", "printf fastfetch"],
                },
                {
                    "role": "shell",
                    "name": "Shell",
                    "command": ["/bin/sh", "-c", "sleep 30"],
                },
            ],
        }
        created = await self.send_request(reader, writer, {
            "id": 1,
            "op": "create_workspace",
            "workspace": definition,
        })

        workspace = created["workspace"]
        self.assertEqual(workspace["layout"]["axis"], "y")
        self.assertEqual(workspace["layout"]["ratio"], 0.68)
        top, bottom = workspace["panes"]
        self.assertEqual(top["role"], "system-info")
        self.assertEqual(bottom["role"], "shell")
        self.assertEqual(top["neighbors"], {"down": bottom["id"]})
        self.assertEqual(bottom["neighbors"], {"up": top["id"]})

        updated = await self.send_request(reader, writer, {
            "id": 2,
            "op": "set_workspace_ratio",
            "workspace_id": workspace["id"],
            "ratio": 0.54,
        })
        self.assertTrue(updated["ok"])
        self.assertEqual(updated["workspace"]["layout"]["ratio"], 0.54)

        invalid_ratio = await self.send_request(reader, writer, {
            "id": 3,
            "op": "set_workspace_ratio",
            "workspace_id": workspace["id"],
            "ratio": 0.95,
        })
        self.assertFalse(invalid_ratio["ok"])
        self.assertEqual(
            self.server.workspaces[workspace["id"]].layout["ratio"], 0.54)

        repeated = await self.send_request(reader, writer, {
            "id": 4,
            "op": "create_workspace",
            "workspace": definition,
        })
        self.assertEqual(repeated["workspace"]["id"], workspace["id"])
        sessions = await self.send_request(reader, writer, {
            "id": 5,
            "op": "list",
        })
        self.assertEqual(len(sessions["sessions"]), 2)

        listed = await self.send_request(reader, writer, {
            "id": 6,
            "op": "list_workspaces",
        })
        self.assertEqual(
            listed["workspaces"][0]["layout"]["ratio"], 0.54)
        self.assertEqual(listed["workspaces"][0]["id"], workspace["id"])
        writer.close()
        await writer.wait_closed()

    async def test_invalid_workspace_does_not_leave_partial_sessions(self):
        reader, writer = await self.connect()
        response = await self.send_request(reader, writer, {
            "id": 1,
            "op": "create_workspace",
            "workspace": {
                "name": "invalid",
                "layout": {"type": "split", "axis": "y", "ratio": 0.5},
                "panes": [
                    {"role": "first", "name": "First",
                     "command": ["/bin/sh", "-c", "sleep 30"]},
                    {"role": "second", "name": "Second", "command": []},
                ],
            },
        })
        self.assertFalse(response["ok"])

        listed = await self.send_request(reader, writer, {
            "id": 2,
            "op": "list",
        })
        self.assertEqual(listed["sessions"], [])
        writer.close()
        await writer.wait_closed()

    async def test_ensure_runtime_starts_only_one_daemon_and_stops_cleanly(self):
        with tempfile.TemporaryDirectory() as directory:
            socket_path = Path(directory) / "runtime" / "terminal.sock"
            await runtime.ensure_runtime(socket_path)
            await runtime.ensure_runtime(socket_path)

            response = await runtime.request(socket_path, {
                "id": 1,
                "op": "ping",
            })
            self.assertEqual(response["protocol"], 1)

            await runtime.request(socket_path, {
                "id": 2,
                "op": "shutdown",
            })
            for _ in range(100):
                if not socket_path.exists():
                    break
                await asyncio.sleep(0.02)
            self.assertFalse(socket_path.exists())

    async def test_create_attach_replays_output_and_reports_exit(self):
        reader, writer = await self.connect()
        created = await self.send_request(reader, writer, {
            "id": 1,
            "op": "create",
            "name": "replay-test",
            "command": ["/bin/sh", "-c", "printf 'first\\r\\n'; sleep 0.1; printf 'last\\r\\n'"],
        })
        self.assertTrue(created["ok"])
        session_id = created["session"]["id"]

        for _ in range(100):
            listed = await self.send_request(
                reader, writer, {"id": 2, "op": "list"})
            session = listed["sessions"][0]
            if not session["running"]:
                break
            await asyncio.sleep(0.02)
        self.assertFalse(session["running"])
        self.assertEqual(session["returncode"], 0)

        attached_reader, attached_writer = await self.connect()
        attached_writer.write(runtime.encode_frame({
            "id": 3,
            "op": "attach",
            "session_id": session_id,
            "mode": "read_only",
        }))
        await attached_writer.drain()
        attached = json.loads(await attached_reader.readline())
        self.assertTrue(attached["ok"])
        self.assertEqual(attached["event"], "attached")

        replayed = bytearray()
        while len(replayed) < attached["history_bytes"]:
            event = json.loads(await asyncio.wait_for(
                attached_reader.readline(), timeout=3))
            self.assertEqual(event["event"], "history")
            replayed.extend(base64.b64decode(event["data"], validate=True))
        self.assertIn(b"first", replayed)
        self.assertIn(b"last", replayed)

        attached_writer.close()
        await attached_writer.wait_closed()
        writer.close()
        await writer.wait_closed()

    async def test_single_controller_and_read_only_attach(self):
        created_reader, created_writer = await self.connect()
        created = await self.send_request(created_reader, created_writer, {
            "id": 1,
            "op": "create",
            "command": [
                sys.executable,
                "-c",
                "import fcntl,struct,sys,termios; "
                "value=sys.stdin.readline().strip(); "
                "print('got:'+value); "
                "print(*struct.unpack('HHHH', "
                "fcntl.ioctl(0,termios.TIOCGWINSZ,b'\\0'*8)), flush=True)",
            ],
            "pixel_width": 960,
            "pixel_height": 540,
        })
        session_id = created["session"]["id"]

        controller_reader, controller_writer = await self.connect()
        controller_writer.write(runtime.encode_frame({
            "id": 2,
            "op": "attach",
            "session_id": session_id,
            "mode": "control",
        }))
        await controller_writer.drain()
        controller_attached = json.loads(await controller_reader.readline())
        self.assertTrue(controller_attached["ok"])

        observer_reader, observer_writer = await self.connect()
        observer_writer.write(runtime.encode_frame({
            "id": 3,
            "op": "attach",
            "session_id": session_id,
            "mode": "control",
        }))
        await observer_writer.drain()
        denied = json.loads(await observer_reader.readline())
        self.assertFalse(denied["ok"])
        self.assertIn("controlling client", denied["error"])

        observer_writer.write(runtime.encode_frame({
            "id": 4,
            "op": "attach",
            "session_id": session_id,
            "mode": "read_only",
        }))
        await observer_writer.drain()
        observer_attached = json.loads(await observer_reader.readline())
        self.assertTrue(observer_attached["ok"])

        controller_writer.write(runtime.encode_frame({
            "id": 5,
            "op": "resize",
            "session_id": session_id,
            "rows": 40,
            "columns": 120,
            "pixel_width": 1440,
            "pixel_height": 800,
        }))
        await controller_writer.drain()
        resized = json.loads(await controller_reader.readline())
        self.assertTrue(resized["ok"])
        self.assertEqual(resized["rows"], 40)
        self.assertEqual(resized["columns"], 120)
        self.assertEqual(resized["pixel_width"], 1440)
        self.assertEqual(resized["pixel_height"], 800)

        controller_writer.write(runtime.encode_frame({
            "id": 6,
            "op": "input",
            "session_id": session_id,
            "data": base64.b64encode(b"runtime-input\n").decode("ascii"),
        }))
        await controller_writer.drain()
        input_ack = None
        output = None
        while input_ack is None or output is None:
            message = json.loads(await asyncio.wait_for(
                controller_reader.readline(), timeout=3))
            if message.get("id") == 6:
                input_ack = message
            elif message.get("event") == "output":
                output = message
        self.assertTrue(input_ack["ok"])
        observed_output = bytearray(base64.b64decode(output["data"], validate=True))
        while b"40 120 1440 800" not in observed_output:
            message = json.loads(await asyncio.wait_for(
                controller_reader.readline(), timeout=3))
            if message.get("event") == "output":
                observed_output.extend(
                    base64.b64decode(message["data"], validate=True))
        self.assertIn(b"got:runtime-input", observed_output)

        for writer in (controller_writer, observer_writer, created_writer):
            writer.close()
            await writer.wait_closed()

    async def test_invalid_command_is_rejected(self):
        reader, writer = await self.connect()
        response = await self.send_request(reader, writer, {
            "id": 1,
            "op": "create",
            "command": "echo unsafe",
        })
        self.assertFalse(response["ok"])
        self.assertIn("non-empty array", response["error"])
        writer.close()
        await writer.wait_closed()

    async def test_replay_limit_rejects_late_attach(self):
        self.server.replay_limit = 4
        reader, writer = await self.connect()
        created = await self.send_request(reader, writer, {
            "id": 1,
            "op": "create",
            "command": ["/bin/sh", "-c", "printf 12345"],
        })
        session_id = created["session"]["id"]
        for _ in range(100):
            listed = await self.send_request(
                reader, writer, {"id": 2, "op": "list"})
            session = listed["sessions"][0]
            if not session["running"]:
                break
            await asyncio.sleep(0.02)
        self.assertFalse(session["history_available"])

        attached_reader, attached_writer = await self.connect()
        refused = await self.send_request(attached_reader, attached_writer, {
            "id": 3,
            "op": "attach",
            "session_id": session_id,
        })
        self.assertFalse(refused["ok"])
        self.assertIn("history is unavailable", refused["error"])
        for stream in (writer, attached_writer):
            stream.close()
            await stream.wait_closed()


if __name__ == "__main__":
    unittest.main()
