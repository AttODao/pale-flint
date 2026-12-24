#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Automated test suite for compiled POSIX C pale-flint-ctl."""

from __future__ import annotations

import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time


class MockUnixServer:
    def __init__(self, sock_path: str, handler):
        self.sock_path = sock_path
        self.handler = handler
        self.received: list[dict] = []
        self._stop = threading.Event()
        self._sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        if os.path.exists(sock_path):
            os.unlink(sock_path)
        self._sock.bind(sock_path)
        self._sock.listen(16)
        self._sock.settimeout(0.1)
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def start(self) -> None:
        self._thread.start()

    def _serve(self) -> None:
        while not self._stop.is_set():
            try:
                conn, _ = self._sock.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with conn:
                data = b""
                while b"\n" not in data:
                    chunk = conn.recv(4096)
                    if not chunk:
                        break
                    data += chunk
                line = data.decode("utf-8").strip()
                if not line:
                    continue
                req = json.loads(line)
                self.received.append(req)
                resp = self.handler(req)
                conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))

    def close(self) -> None:
        self._stop.set()
        self._sock.close()
        self._thread.join(timeout=2.0)
        if os.path.exists(self.sock_path):
            os.unlink(self.sock_path)


def run_ctl(ctl_bin: str, args: list[str], env: dict[str, str]) -> tuple[int, str, str, float]:
    t0 = time.perf_counter()
    proc = subprocess.run(
        [ctl_bin, *args],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    return proc.returncode, proc.stdout, proc.stderr, elapsed_ms


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: test_pale_flint_ctl.py <path-to-pale-flint-ctl>", file=sys.stderr)
        return 2
    ctl_bin = sys.argv[1]

    with tempfile.TemporaryDirectory() as tmp:
        shell_sock = os.path.join(tmp, "pale-flint.sock")
        sysmon_sock = os.path.join(tmp, "pale-flint-sysmon.sock")
        files_sock = os.path.join(tmp, "pale-flint-files.sock")
        settings_sock = os.path.join(tmp, "pale-flint-settings.sock")
        clock_sock = os.path.join(tmp, "pale-flint-clock-calendar.sock")
        daemon_sock = os.path.join(tmp, "pale-flintd.sock")

        def shell_handler(req: dict) -> dict:
            if req.get("target") == "bad":
                return {"ok": False, "error": "unknown target: bad"}
            if req.get("target") == "debug":
                if req.get("action") == "state":
                    return {"ok": True, "compositor": "mock", "monitorCount": 1}
                if req.get("action") == "layout":
                    # Exercise dynamic response buffer (> 16 KiB)
                    items = [{"id": i, "surface": "StatusBar", "text": "x" * 32} for i in range(400)]
                    return {"ok": True, "surfaces": [], "items": items}
                return {"ok": False, "error": "debug ipc disabled"}
            return {"ok": True}

        shell_srv = MockUnixServer(shell_sock, shell_handler)
        sysmon_srv = MockUnixServer(sysmon_sock, lambda _r: {"ok": True})
        files_srv = MockUnixServer(files_sock, lambda _r: {"ok": True})
        settings_srv = MockUnixServer(settings_sock, lambda _r: {"ok": True})
        clock_srv = MockUnixServer(clock_sock, lambda _r: {"ok": True})
        daemon_srv = MockUnixServer(daemon_sock, lambda _r: {"ok": True, "data": {"status": "ok"}})
        shell_srv.start()
        sysmon_srv.start()
        files_srv.start()
        settings_srv.start()
        clock_srv.start()
        daemon_srv.start()

        try:
            env = {
                "PATH": os.environ.get("PATH", ""),
                "XDG_RUNTIME_DIR": tmp,
                "PALE_FLINT_NO_FALLBACK": "1",
            }

            # 1. Help flag
            rc, out, _, _ = run_ctl(ctl_bin, ["--help"], env)
            assert rc == 0 and "pale-flint-ctl" in out, f"help failed: rc={rc}"

            # 2. Hot-path shell dispatch + latency check (<5 ms; target <1 ms)
            latencies = []
            for _ in range(10):
                rc, _, err, ms = run_ctl(ctl_bin, ["panel", "toggle", "help"], env)
                assert rc == 0, f"panel toggle failed: rc={rc} err={err}"
                latencies.append(ms)
            median_ms = sorted(latencies)[len(latencies) // 2]
            print(f"panel toggle median round-trip: {median_ms:.3f} ms (min={min(latencies):.3f} ms)")
            assert median_ms < 5.0, f"round-trip too slow: {median_ms:.3f} ms"
            assert shell_srv.received[-1] == {
                "target": "panel",
                "action": "toggle",
                "args": ["help"],
            }

            # 3. JSON escaping + action normalization + note append join
            tricky = 'quote "here" \\ slash\nnewline\ttab'
            rc, _, err, _ = run_ctl(ctl_bin, ["note", "append", tricky, "extra"], env)
            assert rc == 0, f"note append failed: {err}"
            assert shell_srv.received[-1] == {
                "target": "note",
                "action": "append",
                "args": [f"{tricky} extra"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["audio", "mic-mute"], env)
            assert rc == 0, f"mic-mute failed: {err}"
            assert shell_srv.received[-1] == {
                "target": "audio",
                "action": "micMute",
                "args": [],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["window", "split-ratio"], env)
            assert rc == 0
            assert shell_srv.received[-1] == {
                "target": "window",
                "action": "splitRatio",
                "args": ["cycle"],
            }

            # 4. Error propagation
            rc, _, err, _ = run_ctl(ctl_bin, ["bad", "action"], env)
            assert rc == 1 and "unknown target: bad" in err, f"expected error propagation, got rc={rc} err={err}"

            # 4b. Opt-in debug state & large debug layout JSON stdout output
            rc, out, err, _ = run_ctl(ctl_bin, ["debug", "state"], env)
            assert rc == 0, f"debug state failed: rc={rc} err={err}"
            st = json.loads(out)
            assert st["ok"] is True and st["compositor"] == "mock" and st["monitorCount"] == 1

            rc, out, err, _ = run_ctl(ctl_bin, ["debug", "layout"], env)
            assert rc == 0, f"debug layout failed: rc={rc} err={err}"
            assert len(out) > 16384, f"expected large layout payload, got {len(out)} bytes"
            ly = json.loads(out)
            assert ly["ok"] is True and len(ly["items"]) == 400

            rc, _, err, _ = run_ctl(ctl_bin, ["debug", "disabled-test"], env)
            assert rc == 1 and "debug ipc disabled" in err, f"expected debug error, got rc={rc} err={err}"

            # 5. App routing over Unix sockets (sysmon & files)
            rc, _, err, _ = run_ctl(ctl_bin, ["sysmon", "open", "cleanup"], env)
            assert rc == 0, f"sysmon open failed: {err}"
            assert sysmon_srv.received[-1] == {
                "target": "sysmon",
                "action": "open",
                "args": ["cleanup"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["files", "open", "/home/alice/Docs"], env)
            assert rc == 0, f"files open failed: {err}"
            assert files_srv.received[-1] == {
                "target": "files",
                "action": "open",
                "args": ["/home/alice/Docs"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["settings", "open", "display"], env)
            assert rc == 0, f"settings open failed: {err}"
            assert settings_srv.received[-1] == {
                "target": "settings",
                "action": "open",
                "args": ["display"],
            }

            # 5b. Settings routes to live shell socket when standalone settings socket is absent
            settings_srv.close()
            rc, _, err, _ = run_ctl(ctl_bin, ["settings", "open", "network"], env)
            assert rc == 0, f"settings shell-routing failed: {err}"
            assert shell_srv.received[-1] == {
                "target": "settings",
                "action": "open",
                "args": ["network"],
            }

            # 6. App spawn fallback when app socket is absent
            files_srv.close()
            marker = os.path.join(tmp, "files-spawned.txt")
            mock_files = os.path.join(tmp, "mock-files")
            with open(mock_files, "w", encoding="utf-8") as f:
                f.write(
                    "#!/bin/sh\n"
                    f"printf '%s' \"${{PALE_FLINT_FILES_INITIAL_PATH:-}}\" > '{marker}'\n"
                )
            os.chmod(mock_files, 0o755)
            env_spawn = dict(env)
            env_spawn["PALE_FLINT_FILES_BIN"] = mock_files
            rc, _, err, _ = run_ctl(ctl_bin, ["files", "open", "/tmp/test-dir"], env_spawn)
            assert rc == 0, f"files spawn failed: {err}"
            for _ in range(30):
                if os.path.exists(marker):
                    break
                time.sleep(0.05)
            assert os.path.exists(marker), "mock files binary was not spawned"
            with open(marker, "r", encoding="utf-8") as f:
                assert f.read() == "/tmp/test-dir"

            # 7. Clock & Calendar single-instance routing + direct daemon RPC shortcuts
            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "open", "standby"], env)
            assert rc == 0, f"clock open failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["clock/standby"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "open", "week", "--date", "2026-12-24", "--new"], env)
            assert rc == 0, f"calendar open failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["calendar/week?date=2026-12-24&new=1"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "ics", "/tmp/invite.ics"], env)
            assert rc == 0, f"calendar ics failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["ics:/tmp/invite.ics"],
            }

            # M18: toggle without explicit tab/view sends empty arg so running app toggles/closes cleanly
            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "toggle"], env)
            assert rc == 0, f"clock toggle failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "toggle",
                "args": [""],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "toggle"], env)
            assert rc == 0, f"calendar toggle failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "toggle",
                "args": [""],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "toggle", "timers"], env)
            assert rc == 0, f"clock toggle timers failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "toggle",
                "args": ["clock/timers"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "toggle", "week"], env)
            assert rc == 0, f"calendar toggle week failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "toggle",
                "args": ["calendar/week"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "open"], env)
            assert rc == 0, f"clock open default failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["clock/alarms"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "open"], env)
            assert rc == 0, f"calendar open default failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["calendar/month"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "close"], env)
            assert rc == 0, f"clock close failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "close",
                "args": [],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "close"], env)
            assert rc == 0, f"calendar close failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "close",
                "args": [],
            }

            # M19: percent-decode file:// URIs (spaces + UTF-8 Japanese chars); keep plain paths literal
            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "open", "file:///tmp/my%20event%20%E4%BA%88%E5%AE%9A.ics"], env)
            assert rc == 0, f"calendar open file URI failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["ics:/tmp/my event 予定.ics"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "ics", "file://localhost/tmp/test%20%E6%97%A5%E6%9C%AC%E8%AA%9E.ics"], env)
            assert rc == 0, f"calendar ics file URI failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["ics:/tmp/test 日本語.ics"],
            }

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "ics", "/tmp/literal%20name.ics"], env)
            assert rc == 0, f"calendar ics plain path failed: {err}"
            assert clock_srv.received[-1] == {
                "target": "clockcalendar",
                "action": "open",
                "args": ["ics:/tmp/literal%20name.ics"],
            }

            rc, out, err, _ = run_ctl(ctl_bin, ["clock", "timer", "start", "3m", "--label", "Tea"], env)
            assert rc == 0, f"clock timer start failed: {err}"
            assert daemon_srv.received[-1]["method"] == "clock.timer.create"
            assert daemon_srv.received[-1]["params"] == {"label": "Tea", "durationMs": 180000, "autoStart": True}

            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "alarm", "dismiss", "alm_1"], env)
            assert rc == 0, f"clock alarm dismiss failed: {err}"
            assert daemon_srv.received[-1]["method"] == "clock.alarm.respond"
            assert daemon_srv.received[-1]["params"] == {"id": "alm_1", "action": "dismiss"}

            rc, _, err, _ = run_ctl(ctl_bin, ["clock", "alarm", "dismiss"], env)
            assert rc == 0, f"clock alarm dismiss empty id failed: {err}"
            assert daemon_srv.received[-1]["method"] == "clock.alarm.respond"
            assert daemon_srv.received[-1]["params"] == {"id": "", "action": "dismiss"}

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "quick-add", "Tomorrow 14:00 Sync"], env)
            assert rc == 0, f"calendar quick-add failed: {err}"
            assert daemon_srv.received[-1]["method"] == "calendar.event.quickAdd"
            assert daemon_srv.received[-1]["params"] == {"input": "Tomorrow 14:00 Sync", "commit": True}

            rc, _, err, _ = run_ctl(ctl_bin, ["calendar", "sync", "--source", "radicale"], env)
            assert rc == 0, f"calendar sync failed: {err}"
            assert daemon_srv.received[-1]["method"] == "calendar.source.syncNow"
            assert daemon_srv.received[-1]["params"] == {"sourceId": "radicale"}

            print("ALL pale-flint-ctl tests PASSED")
        finally:
            shell_srv.close()
            sysmon_srv.close()
            files_srv.close()
            settings_srv.close()
            clock_srv.close()
            daemon_srv.close()

    return 0


if __name__ == "__main__":
    sys.exit(main())
