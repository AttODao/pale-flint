#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit & security tests for helpers/sysmon-probe and helpers/sysmon-cleanup.

All destructive execution tests run strictly inside isolated tempfile sandboxes
via --root-prefix / --home and never touch host files or invoke pkexec/nix.
"""

from __future__ import annotations

import argparse
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[2]
PROBE_BIN = REPO_ROOT / "helpers" / "sysmon-probe"
CLEANUP_BIN = REPO_ROOT / "helpers" / "sysmon-cleanup"


def run_probe(args: list[str], env: dict[str, str] | None = None) -> tuple[int, dict]:
    proc = subprocess.run(
        [sys.executable, str(PROBE_BIN), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )
    data = json.loads(proc.stdout) if proc.stdout.strip() else {}
    return proc.returncode, data


def run_cleanup(args: list[str], env: dict[str, str] | None = None) -> tuple[int, list[dict]]:
    proc = subprocess.run(
        [sys.executable, str(CLEANUP_BIN), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )
    events = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
    return proc.returncode, events


def write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def write_bytes(path: Path, data: bytes, age_days: float | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    if age_days is not None:
        ts = time.time() - age_days * 86400
        os.utime(path, (ts, ts))


class SysmonProbeTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="sysmon-probe-test-")
        self.root = Path(self._tmp.name)
        self.proc = self.root / "proc"
        self.sys = self.root / "sys"
        self.home = self.root / "home" / "alice"
        self.proc.mkdir(parents=True)
        self.sys.mkdir(parents=True)
        self.home.mkdir(parents=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _base_args(self) -> list[str]:
        return [
            "--proc-root",
            str(self.proc),
            "--sys-root",
            str(self.sys),
            "--home",
            str(self.home),
            "--root-prefix",
            str(self.root),
        ]

    def test_snapshot_tablet_full_hardware(self) -> None:
        write_text(self.proc / "sys/kernel/hostname", "attopad\n")
        write_text(self.proc / "sys/kernel/osrelease", "6.12.5-attopad\n")
        write_text(self.root / "etc/os-release", 'PRETTY_NAME="NixOS 25.05 (Warbler)"\n')
        write_text(self.proc / "uptime", "7260.55 12000.00\n")
        write_text(self.proc / "loadavg", "0.42 0.31 0.25 1/240 1234\n")

        # NixOS generation symlink
        prof_dir = self.root / "nix/var/nix/profiles"
        prof_dir.mkdir(parents=True)
        os.symlink("system-87-link", prof_dir / "system")

        write_text(
            self.proc / "stat",
            "cpu  1000 100 500 8400 0 0 0 0 0 0\n"
            "cpu0 500 50 250 4200 0 0 0 0 0 0\n"
            "cpu1 500 50 250 4200 0 0 0 0 0 0\n",
        )
        write_text(self.sys / "devices/system/cpu/cpu0/cpufreq/scaling_cur_freq", "2400000\n")
        write_text(self.sys / "devices/system/cpu/cpu0/cpufreq/scaling_governor", "schedutil\n")

        write_text(
            self.proc / "meminfo",
            "MemTotal:       16777216 kB\n"
            "MemFree:         2097152 kB\n"
            "MemAvailable:    8388608 kB\n"
            "Buffers:          524288 kB\n"
            "Cached:          4194304 kB\n"
            "SReclaimable:     262144 kB\n"
            "AnonPages:       5242880 kB\n"
            "SwapTotal:       4194304 kB\n"
            "SwapFree:        3145728 kB\n",
        )
        write_text(self.sys / "block/zram0/mm_stat", "104857600 52428800 60000000 0 0 0 0 0\n")

        # Adreno KGSL GPU
        write_text(self.sys / "class/kgsl/kgsl-3d0/gpu_busy_percentage", "42 %\n")
        write_text(self.sys / "class/kgsl/kgsl-3d0/gpuclk", "680000000\n")
        write_text(self.sys / "class/kgsl/kgsl-3d0/gpu_model", "Adreno 740\n")
        write_text(self.sys / "class/kgsl/kgsl-3d0/temp", "48500\n")

        # Battery
        bat = self.sys / "class/power_supply/battery"
        write_text(bat / "capacity", "76\n")
        write_text(bat / "status", "Discharging\n")
        write_text(bat / "voltage_now", "3900000\n")
        write_text(bat / "current_now", "1500000\n")
        write_text(bat / "charge_full", "8800000\n")
        write_text(bat / "charge_now", "6000000\n")
        write_text(bat / "temp", "345\n")
        write_text(bat / "charge_control_end_threshold", "80\n")

        # Network (lo should be excluded)
        write_text(
            self.proc / "net/dev",
            "Inter-|   Receive\n"
            " face |bytes packets errs drop fifo frame compressed multicast|bytes packets\n"
            "    lo: 9999 10 0 0 0 0 0 0 9999 10 0 0 0 0 0 0\n"
            " wlan0: 123456 100 0 0 0 0 0 0 654321 90 0 0 0 0 0 0\n",
        )
        write_text(self.sys / "class/net/wlan0/operstate", "up\n")
        (self.sys / "class/net/wlan0/wireless").mkdir(parents=True)
        write_text(
            self.proc / "net/wireless",
            "Inter-| sta-|   Quality\n"
            " face | tus | link level noise\n"
            " wlan0: 0000   58.  -52.  -256\n",
        )

        # Diskstats (exclude loop0, zram0, nvme0n1p1)
        write_text(
            self.proc / "diskstats",
            "   7 0 loop0 1 0 100 0 1 0 100 0 0 0 0\n"
            " 253 0 zram0 1 0 100 0 1 0 100 0 0 0 0\n"
            " 259 0 nvme0n1 10 0 200 0 10 0 400 0 0 0 0\n"
            " 259 1 nvme0n1p1 10 0 200 0 10 0 400 0 0 0 0\n",
        )

        # Thermals (bogus 0 and 200C skipped)
        write_text(self.sys / "class/thermal/thermal_zone0/type", "soc-thermal\n")
        write_text(self.sys / "class/thermal/thermal_zone0/temp", "54200\n")
        write_text(self.sys / "class/thermal/thermal_zone0/trip_point_0_type", "critical\n")
        write_text(self.sys / "class/thermal/thermal_zone0/trip_point_0_temp", "95000\n")
        write_text(self.sys / "class/thermal/thermal_zone1/type", "bogus\n")
        write_text(self.sys / "class/thermal/thermal_zone1/temp", "0\n")

        write_text(self.proc / "mounts", "/dev/nvme0n1p2 / ext4 rw,relatime 0 0\n")

        rc, data = run_probe(["snapshot", *self._base_args()])
        self.assertEqual(rc, 0)
        self.assertEqual(data["host"]["hostname"], "attopad")
        self.assertEqual(data["host"]["nixGeneration"], 87)
        self.assertEqual(data["host"]["osPretty"], "NixOS 25.05 (Warbler)")
        self.assertEqual(data["cpu"]["total"]["busy"], 1600)
        self.assertEqual(data["cpu"]["total"]["total"], 10000)
        self.assertEqual(len(data["cpu"]["cores"]), 2)
        self.assertEqual(data["cpu"]["cores"][0]["freqKHz"], 2400000)
        self.assertEqual(data["memory"]["zramUsedBytes"], 60000000)
        self.assertTrue(data["gpu"]["available"])
        self.assertEqual(data["gpu"]["name"], "Adreno 740")
        self.assertEqual(data["gpu"]["busyPercent"], 42)
        self.assertEqual(data["gpu"]["freqMHz"], 680)
        self.assertEqual(data["gpu"]["tempCelsius"], 48.5)
        self.assertTrue(data["battery"]["available"])
        self.assertEqual(data["battery"]["percent"], 76)
        self.assertEqual(data["battery"]["powerWatts"], 5.85)
        self.assertEqual(data["battery"]["tempCelsius"], 34.5)
        self.assertEqual(data["battery"]["remainingMinutes"], 240)
        self.assertEqual(data["battery"]["capacityMah"], 8800)
        self.assertEqual(data["battery"]["chargeLimitPercent"], 80)
        self.assertEqual(len(data["network"]["interfaces"]), 1)
        self.assertEqual(data["network"]["interfaces"][0]["name"], "wlan0")
        self.assertEqual(data["network"]["interfaces"][0]["signalDbm"], -52)
        self.assertEqual(data["diskIo"]["readBytes"], 200 * 512)
        self.assertEqual(data["diskIo"]["writeBytes"], 400 * 512)
        self.assertEqual(len(data["thermals"]), 1)
        self.assertEqual(data["thermals"][0]["tempCelsius"], 54.2)

    def test_snapshot_desktop_missing_battery_and_gpu(self) -> None:
        write_text(self.proc / "stat", "cpu 10 0 10 80 0 0 0 0 0 0\n")
        write_text(self.proc / "meminfo", "MemTotal: 8192 kB\nMemAvailable: 4096 kB\n")
        rc, data = run_probe(["snapshot", *self._base_args()])
        self.assertEqual(rc, 0)
        self.assertFalse(data["battery"]["available"])
        self.assertFalse(data["gpu"]["available"])
        self.assertIsNone(data["host"]["nixGeneration"])

    def test_snapshot_skips_runtime_suspended_and_slow_disk_hwmon(self) -> None:
        write_text(self.proc / "stat", "cpu 10 0 10 80 0 0 0 0 0 0\n")
        write_text(self.proc / "meminfo", "MemTotal: 8192 kB\nMemAvailable: 4096 kB\n")
        # hwmon0 is runtime-suspended and must be skipped without waking hardware
        write_text(self.sys / "class/hwmon/hwmon0/name", "amdgpu_sleeping\n")
        write_text(self.sys / "class/hwmon/hwmon0/device/power/runtime_status", "suspended\n")
        write_text(self.sys / "class/hwmon/hwmon0/temp1_input", "47000\n")
        # hwmon1 is nvme SMART hwmon (can block >1s in APST wake) and must be skipped
        write_text(self.sys / "class/hwmon/hwmon1/name", "nvme\n")
        write_text(self.sys / "class/hwmon/hwmon1/device/power/runtime_status", "unsupported\n")
        write_text(self.sys / "class/hwmon/hwmon1/temp1_input", "46000\n")
        # hwmon2 is active CPU coretemp and must be reported
        write_text(self.sys / "class/hwmon/hwmon2/name", "coretemp\n")
        write_text(self.sys / "class/hwmon/hwmon2/device/power/runtime_status", "active\n")
        write_text(self.sys / "class/hwmon/hwmon2/temp1_input", "52000\n")
        write_text(self.sys / "class/hwmon/hwmon2/temp1_label", "Package id 0\n")

        rc, data = run_probe(["snapshot", *self._base_args()])
        self.assertEqual(rc, 0)
        labels = [z["label"] for z in data["thermals"]]
        self.assertNotIn("amdgpu_sleeping", labels)
        self.assertNotIn("nvme", labels)
        self.assertIn("coretemp: Package id 0", labels)

    def test_processes_classification_and_vanished_pid(self) -> None:
        my_uid = os.getuid()
        # PID 1 (system, cannot signal)
        write_text(self.proc / "1/stat", "1 (systemd) S 0 1 1 0 -1 0 0 0 0 0 10 5 0 0 20 0 1 0 100 0 50 0\n")
        write_text(self.proc / "1/status", "Name:\tsystemd\nUid:\t0\t0\t0\t0\n")
        write_text(self.proc / "1/cgroup", "0::/init.scope\n")

        # User GUI app (app-*.scope, canSignal True)
        write_text(self.proc / "2001/stat", "2001 (firefox (main)) R 1 2001 2001 0 -1 0 0 0 0 0 200 50 0 0 20 0 4 0 100 0 1000 0\n")
        write_text(self.proc / "2001/status", f"Name:\tfirefox\nUid:\t{my_uid}\t{my_uid}\t{my_uid}\t{my_uid}\n")
        (self.proc / "2001/cmdline").write_bytes(b"/usr/bin/firefox\x00--new-window\x00")
        write_text(self.proc / "2001/cgroup", "0::/user.slice/user-1000.slice/app-firefox.scope\n")

        # DroidLoom process
        write_text(self.proc / "3001/stat", "3001 (surfaceflinger) S 1 3001 3001 0 -1 0 0 0 0 0 80 20 0 0 20 0 2 0 100 0 500 0\n")
        write_text(self.proc / "3001/status", "Name:\tsurfaceflinger\nUid:\t0\t0\t0\t0\n")
        write_text(self.proc / "3001/cgroup", "0::/system.slice/droidloom.service\n")

        # Vanished/broken PID directory (no stat file)
        (self.proc / "9999").mkdir()

        rc, data = run_probe(["processes", *self._base_args()])
        self.assertEqual(rc, 0)
        self.assertEqual(data["totalThreads"], 7)
        by_pid = {p["pid"]: p for p in data["processes"]}
        self.assertNotIn(9999, by_pid)
        self.assertEqual(by_pid[1]["kind"], "system")
        self.assertFalse(by_pid[1]["canSignal"])
        self.assertEqual(by_pid[2001]["kind"], "app")
        self.assertTrue(by_pid[2001]["canSignal"])
        self.assertEqual(by_pid[2001]["cpuTicks"], 250)
        self.assertEqual(by_pid[3001]["kind"], "droidloom")
        self.assertFalse(by_pid[3001]["canSignal"])

    def test_storage_and_cleanup_scan(self) -> None:
        write_text(
            self.proc / "mounts",
            "proc /proc proc rw 0 0\n"
            "tmpfs /run tmpfs rw 0 0\n"
            "/dev/nvme0n1p2 / ext4 rw 0 0\n"
            "/dev/nvme0n1p2 /nix/store ext4 ro 0 0\n",
        )
        write_bytes(self.home / ".local/share/Trash/files/old.bin", b"x" * 2048)
        write_bytes(self.home / ".cache/thumbnails/thumb.png", b"y" * 4096)
        write_bytes(self.home / ".cache/important-user-data/secret.db", b"z" * 8192)
        write_bytes(self.home / "Downloads/ancient.iso", b"a" * 1024, age_days=45)
        write_bytes(self.home / "Downloads/fresh.iso", b"b" * 1024, age_days=2)

        rc, st_data = run_probe(["storage", *self._base_args()])
        self.assertEqual(rc, 0)
        self.assertEqual(len(st_data["mounts"]), 1)
        self.assertEqual(st_data["mounts"][0]["mountpoint"], "/")
        self.assertGreater(st_data["categories"]["cacheAndLogs"], 0)

        rc, scan = run_probe(["cleanup-scan", "--nix-policy", "keep3", *self._base_args()])
        self.assertEqual(rc, 0)
        self.assertEqual(len(scan["items"]), 8)
        by_id = {i["id"]: i for i in scan["items"]}
        self.assertEqual(by_id["trash"]["estimatedBytes"], 2048)
        # Only allowlisted thumbnails counted, NOT important-user-data!
        self.assertEqual(by_id["userCache"]["estimatedBytes"], 4096)
        self.assertFalse(by_id["droidCache"]["available"])
        self.assertFalse(by_id["nixGc"]["available"])
        self.assertIn("+3", by_id["nixGc"]["previewCmd"])
        self.assertEqual(len(by_id["downloads"]["previewFiles"]), 1)
        self.assertEqual(by_id["downloads"]["previewFiles"][0]["name"], "ancient.iso")

        # Invalid nix policy rejected with exit 2
        rc_bad, bad = run_probe(["cleanup-scan", "--nix-policy", "999d", *self._base_args()])
        self.assertEqual(rc_bad, 2)
        self.assertEqual(bad["error"], "invalid_nix_policy")


class SysmonCleanupTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="sysmon-cleanup-test-")
        self.root = Path(self._tmp.name) / "sandbox"
        self.outside = Path(self._tmp.name) / "outside"
        self.home = self.root / "home" / "alice"
        self.root.mkdir(parents=True)
        self.outside.mkdir(parents=True)
        self.home.mkdir(parents=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _sandbox_args(self) -> list[str]:
        return ["--home", str(self.home), "--root-prefix", str(self.root)]

    def test_validation_rejects_invalid_items_policy_and_traversal(self) -> None:
        rc, evs = run_cleanup(["--items", "trash,rmrf_everything", "--dry-run", *self._sandbox_args()])
        self.assertEqual(rc, 2)
        self.assertEqual(evs[0]["code"], "invalid_item")

        rc, evs = run_cleanup(["--items", "nixGc", "--nix-policy", "forever", "--dry-run", *self._sandbox_args()])
        self.assertEqual(rc, 2)
        self.assertEqual(evs[0]["code"], "invalid_nix_policy")

        for bad_dl in ('["../secret.txt"]', '["sub/file.zip"]', '[".."]'):
            rc, evs = run_cleanup(
                ["--items", "downloads", "--download-files", bad_dl, "--execute", *self._sandbox_args()]
            )
            self.assertEqual(rc, 2)
            self.assertEqual(evs[0]["code"], "invalid_download_files")

    def test_dry_run_does_not_delete(self) -> None:
        f = self.home / ".local/share/Trash/files/keep-during-dry-run.txt"
        write_bytes(f, b"hello")
        rc, evs = run_cleanup(["--items", "trash,nixGc", "--nix-policy", "14d", "--dry-run", *self._sandbox_args()])
        self.assertEqual(rc, 0)
        self.assertTrue(f.exists())
        types = [e["event"] for e in evs]
        self.assertEqual(types[0], "start")
        self.assertIn("dry_run_item", types)
        self.assertEqual(types[-1], "summary")

    def test_execute_sandbox_and_symlink_escape_protection(self) -> None:
        # Outside secret files that MUST NEVER be touched
        outside_file = self.outside / "secret.txt"
        outside_dir_file = self.outside / "dir/precious.txt"
        write_bytes(outside_file, b"TOP-SECRET")
        write_bytes(outside_dir_file, b"DO-NOT-DELETE")

        # 1. Trash: normal file + symlink escape
        trash_file = self.home / ".local/share/Trash/files/junk.txt"
        write_bytes(trash_file, b"junk" * 100)
        os.symlink(outside_file, self.home / ".local/share/Trash/files/escape-link")

        # 2. userCache: allowlisted thumbnails + non-allowlisted important-user-data + symlink escape
        thumb_file = self.home / ".cache/thumbnails/t1.png"
        keep_cache = self.home / ".cache/important-user-data/keep.db"
        write_bytes(thumb_file, b"t" * 512)
        write_bytes(keep_cache, b"important")
        os.symlink(self.outside / "dir", self.home / ".cache/pip")  # direct allowlisted subdir symlink attack!
        os.symlink(self.outside / "dir", self.home / ".cache/thumbnails/escape-dir")

        # 3. droidCache: cache wiped, databases preserved, symlink escape blocked.
        #    Android app data lives under /var/lib/waydroid (Waydroid) or
        #    /var/lib/droidloom (legacy DroidLoom); seed both roots so the
        #    assertion holds for whichever root the helper currently scans.
        droid_cache_files = []
        droid_db_files = []
        for droid_root in (self.root / "var/lib/droidloom", self.root / "var/lib/waydroid"):
            cache_file = droid_root / "data/data/com.example.app/cache/c.bin"
            db_file = droid_root / "data/data/com.example.app/databases/app.db"
            write_bytes(cache_file, b"c" * 256)
            write_bytes(db_file, b"db-data")
            (droid_root / "data/data/com.evil.app").mkdir(parents=True)
            os.symlink(self.outside / "dir", droid_root / "data/data/com.evil.app/cache")
            droid_cache_files.append(cache_file)
            droid_db_files.append(db_file)

        # 4. coredump + /tmp (>3d deleted, fresh kept)
        cd_file = self.root / "var/lib/systemd/coredump/core.123"
        old_tmp = self.root / "tmp/old-user-file.tmp"
        new_tmp = self.root / "tmp/fresh-user-file.tmp"
        write_bytes(cd_file, b"d" * 128)
        write_bytes(old_tmp, b"o" * 64, age_days=5)
        write_bytes(new_tmp, b"n" * 64, age_days=0.1)

        # 5. nixGc in sandbox: protects active (gen 10) and booted (gen 9), removes old (gen 5)
        prof_dir = self.root / "nix/var/nix/profiles"
        prof_dir.mkdir(parents=True)
        run_dir = self.root / "run"
        run_dir.mkdir(parents=True)
        for gen, age in ((5, 20), (9, 15), (10, 1)):
            link = prof_dir / f"system-{gen}-link"
            os.symlink(f"/nix/store/gen-{gen}", link)
            ts = time.time() - age * 86400
            os.utime(link, (ts, ts), follow_symlinks=False)
        os.symlink("system-10-link", prof_dir / "system")
        os.symlink("/nix/var/nix/profiles/system-10-link", run_dir / "current-system")
        os.symlink("/nix/var/nix/profiles/system-9-link", run_dir / "booted-system")

        # 6. downloads: explicit file deleted, unlisted kept
        dl_del = self.home / "Downloads/old.zip"
        dl_keep = self.home / "Downloads/keep.zip"
        write_bytes(dl_del, b"z" * 300, age_days=40)
        write_bytes(dl_keep, b"k" * 300, age_days=40)

        rc, evs = run_cleanup(
            [
                "--items",
                "trash,userCache,coredump,nixGc,droidCache,downloads",
                "--nix-policy",
                "7d",
                "--download-files",
                '["old.zip"]',
                "--execute",
                *self._sandbox_args(),
            ]
        )
        self.assertEqual(rc, 0)
        summary = evs[-1]
        self.assertEqual(summary["event"], "summary")
        self.assertEqual(summary["failed"], [])
        self.assertGreater(summary["freedBytes"], 0)

        # Verify expected deletions
        self.assertFalse(trash_file.exists())
        self.assertFalse(thumb_file.exists())
        self.assertTrue(any(not f.exists() for f in droid_cache_files))
        self.assertFalse(cd_file.exists())
        self.assertFalse(old_tmp.exists())
        self.assertFalse(dl_del.exists())
        self.assertFalse((prof_dir / "system-5-link").is_symlink())

        # Verify all protected / non-allowlisted / outside files survived!
        self.assertTrue(keep_cache.exists())
        for db_file in droid_db_files:
            self.assertTrue(db_file.exists())
        self.assertTrue(new_tmp.exists())
        self.assertTrue(dl_keep.exists())
        self.assertTrue((prof_dir / "system-9-link").is_symlink())
        self.assertTrue((prof_dir / "system-10-link").is_symlink())
        self.assertTrue(outside_file.exists())
        self.assertEqual(outside_file.read_bytes(), b"TOP-SECRET")
        self.assertTrue(outside_dir_file.exists())
        self.assertEqual(outside_dir_file.read_bytes(), b"DO-NOT-DELETE")

        # 7. Downloads symlink escape explicitly blocked with item_error
        os.symlink(outside_file, self.home / "Downloads/evil.zip")
        rc2, evs2 = run_cleanup(
            [
                "--items",
                "downloads",
                "--download-files",
                '["evil.zip"]',
                "--execute",
                *self._sandbox_args(),
            ]
        )
        self.assertEqual(rc2, 1)
        self.assertTrue(any(e["event"] == "item_error" and e["id"] == "downloads" for e in evs2))
        self.assertTrue(outside_file.exists())

    def test_pkexec_and_system_cmd_resolution_and_cancel(self) -> None:
        import importlib.machinery
        import importlib.util
        import stat
        from unittest import mock

        loader = importlib.machinery.SourceFileLoader("sysmon_cleanup_mod", str(CLEANUP_BIN))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        assert spec is not None
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)

        # 1. _find_pkexec prefers setuid wrapper over non-setuid PATH binary
        fake_wrapper = self.root / "wrappers" / "pkexec"
        fake_path_dir = self.root / "pathbin"
        fake_path_pkexec = fake_path_dir / "pkexec"
        write_text(fake_wrapper, "#!/bin/sh\nexit 0\n")
        write_text(fake_path_pkexec, "#!/bin/sh\nexit 0\n")
        os.chmod(fake_wrapper, 0o755)
        os.chmod(fake_path_pkexec, 0o755)

        # Without setuid bit on either, _find_pkexec returns None + clear diagnostic
        found, err = mod._find_pkexec(search_path=str(fake_path_dir), wrapper_path=str(fake_wrapper))
        self.assertIsNone(found)
        self.assertIsNotNone(err)
        self.assertIn("not setuid root", err)

        # With setuid mocked on wrapper_path, _find_pkexec picks wrapper_path
        real_stat = os.stat

        def stat_with_setuid(p, *a, **kw):
            st = real_stat(p, *a, **kw)
            if str(p) == str(fake_wrapper):
                return os.stat_result(
                    (st.st_mode | stat.S_ISUID, *st[1:])
                )
            return st

        with mock.patch.object(mod.os, "stat", side_effect=stat_with_setuid):
            found2, err2 = mod._find_pkexec(search_path=str(fake_path_dir), wrapper_path=str(fake_wrapper))
            self.assertEqual(found2, str(fake_wrapper))
            self.assertIsNone(err2)

        # 2. _resolve_privileged_self resolves Nix .*-wrapped sibling wrapper
        nix_bin = self.root / "nixbin"
        wrapped = nix_bin / ".pale-flint-sysmon-cleanup-wrapped"
        wrapper = nix_bin / "pale-flint-sysmon-cleanup"
        write_text(wrapped, "#!/usr/bin/env python3\n")
        write_text(wrapper, "#!/bin/sh\n")
        os.chmod(wrapped, 0o755)
        os.chmod(wrapper, 0o755)
        self.assertEqual(mod._resolve_privileged_self(str(wrapped)), str(wrapper))

        # 3. _find_system_cmd falls back to NixOS system dirs when PATH is sanitized
        fallback_dir = self.root / "sw" / "bin"
        fake_nix_gc = fallback_dir / "nix-collect-garbage"
        write_text(fake_nix_gc, "#!/bin/sh\nexit 0\n")
        os.chmod(fake_nix_gc, 0o755)
        resolved = mod._find_system_cmd("nix-collect-garbage", search_path="", fallback_dirs=(str(fallback_dir),))
        self.assertEqual(resolved, str(fake_nix_gc))
        self.assertIsNone(mod._find_system_cmd("definitely-missing-bin", search_path="", fallback_dirs=(str(fallback_dir),)))

        # 4. pkexec auth cancel detection (rc == 126 or dismissed stderr)
        self.assertTrue(mod._is_pkexec_auth_cancelled(126, ""))
        self.assertTrue(mod._is_pkexec_auth_cancelled(127, "Error executing command as another user: Request dismissed"))
        self.assertTrue(mod._is_pkexec_auth_cancelled(1, "Not authorized"))
        self.assertFalse(mod._is_pkexec_auth_cancelled(1, "disk full"))

        # 5. End-to-end main() emits auth_cancelled and exits 126 when pkexec returns 126
        class FakeCancelProc:
            def __init__(self) -> None:
                import io
                self.stdout = io.StringIO("")
                self.stderr = io.StringIO("Error executing command as another user: Request dismissed\n")

            def wait(self) -> int:
                return 126

        emitted: list[dict] = []
        with (
            mock.patch.object(mod, "_find_pkexec", return_value=("/run/wrappers/bin/pkexec", None)),
            mock.patch.object(mod.os, "geteuid", return_value=1000),
            mock.patch.object(mod.subprocess, "Popen", return_value=FakeCancelProc()),
            mock.patch.object(mod, "emit", side_effect=emitted.append),
        ):
            rc_cancel = mod.main(["--items", "journal", "--execute", "--home", str(self.home)])
        self.assertEqual(rc_cancel, 126)
        self.assertTrue(any(e.get("event") == "auth_cancelled" and e.get("items") == ["journal"] for e in emitted))
        self.assertFalse(any(e.get("event") == "item_error" for e in emitted))
        self.assertEqual(emitted[-1].get("event"), "summary")
        self.assertTrue(emitted[-1].get("cancelled"))

    def _load_cleanup_mod(self):
        import importlib.machinery
        import importlib.util

        loader = importlib.machinery.SourceFileLoader("sysmon_cleanup_mod_ext", str(CLEANUP_BIN))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        assert spec is not None
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
        return mod

    def _probe_sandbox_args(self) -> list[str]:
        proc_dir = self.root / "proc"
        sys_dir = self.root / "sys"
        proc_dir.mkdir(parents=True, exist_ok=True)
        sys_dir.mkdir(parents=True, exist_ok=True)
        return [
            "--proc-root",
            str(proc_dir),
            "--sys-root",
            str(sys_dir),
            "--home",
            str(self.home),
            "--root-prefix",
            str(self.root),
        ]

    def test_nix_gc_single_and_multi_gen_older_than_cutoff_matches_nix_semantics(self) -> None:
        prof_dir = self.root / "nix/var/nix/profiles"
        prof_dir.mkdir(parents=True)
        run_dir = self.root / "run"
        run_dir.mkdir(parents=True)

        # Case A: Single generation older than cutoff (e.g. attopad system-11-link + recent 12, 70)
        for gen, age in ((11, 45), (12, 3), (70, 1)):
            link = prof_dir / f"system-{gen}-link"
            os.symlink(f"/nix/store/hash-gen-{gen}", link)
            ts = time.time() - age * 86400
            os.utime(link, (ts, ts), follow_symlinks=False)
        os.symlink("system-70-link", prof_dir / "system")
        os.symlink("/nix/store/hash-gen-70", run_dir / "current-system")
        os.symlink("/nix/store/hash-gen-70", run_dir / "booted-system")

        for policy in ("7d", "14d"):
            rc, scan = run_probe(["cleanup-scan", "--nix-policy", policy, *self._probe_sandbox_args()])
            self.assertEqual(rc, 0)
            nix_item = next(i for i in scan["items"] if i["id"] == "nixGc")
            self.assertEqual(nix_item["itemCount"], 0, f"policy={policy} should keep single older gen")
            self.assertEqual(nix_item["estimatedBytes"], 0)

        rc_exec, evs_exec = run_cleanup(
            ["--items", "nixGc", "--nix-policy", "7d", "--execute", *self._sandbox_args()]
        )
        self.assertEqual(rc_exec, 0)
        done_ev = next(e for e in evs_exec if e.get("event") == "item_done" and e.get("id") == "nixGc")
        self.assertEqual(done_ev["deletedCount"], 0)
        self.assertTrue((prof_dir / "system-11-link").is_symlink())

        # Case B: Multiple generations older than cutoff (30d, 20d, 10d + recent 1d)
        for p in list(prof_dir.iterdir()):
            p.unlink()
        for p in list(run_dir.iterdir()):
            p.unlink()
        for gen, age in ((1, 30), (2, 20), (3, 10), (4, 1)):
            link = prof_dir / f"system-{gen}-link"
            os.symlink(f"/nix/store/hash-gen-{gen}", link)
            ts = time.time() - age * 86400
            os.utime(link, (ts, ts), follow_symlinks=False)
        os.symlink("system-4-link", prof_dir / "system")
        os.symlink("/nix/store/hash-gen-4", run_dir / "current-system")
        os.symlink("/nix/store/hash-gen-4", run_dir / "booted-system")

        # 14d policy: gens 1 (30d) and 2 (20d) are older -> 1 deletable (gen 1), gen 2 preserved
        rc14, scan14 = run_probe(["cleanup-scan", "--nix-policy", "14d", *self._probe_sandbox_args()])
        self.assertEqual(rc14, 0)
        nix14 = next(i for i in scan14["items"] if i["id"] == "nixGc")
        self.assertEqual(nix14["itemCount"], 1)

        # 7d policy: gens 1, 2, 3 are older -> 2 deletable (gens 1 & 2), gen 3 boundary preserved
        rc7, scan7 = run_probe(["cleanup-scan", "--nix-policy", "7d", *self._probe_sandbox_args()])
        self.assertEqual(rc7, 0)
        nix7 = next(i for i in scan7["items"] if i["id"] == "nixGc")
        self.assertEqual(nix7["itemCount"], 2)
        self.assertEqual(nix7["estimatedBytes"], 2 * 256 * 1024 * 1024)

        # Execute sandbox 7d cleanup, then rescan -> must report 0 deletable (0 B)
        rc_clean, evs_clean = run_cleanup(
            ["--items", "nixGc", "--nix-policy", "7d", "--execute", *self._sandbox_args()]
        )
        self.assertEqual(rc_clean, 0)
        done7 = next(e for e in evs_clean if e.get("event") == "item_done" and e.get("id") == "nixGc")
        self.assertEqual(done7["deletedCount"], 2)
        self.assertFalse((prof_dir / "system-1-link").is_symlink())
        self.assertFalse((prof_dir / "system-2-link").is_symlink())
        self.assertTrue((prof_dir / "system-3-link").is_symlink())
        self.assertTrue((prof_dir / "system-4-link").is_symlink())

        rc_after, scan_after = run_probe(["cleanup-scan", "--nix-policy", "7d", *self._probe_sandbox_args()])
        self.assertEqual(rc_after, 0)
        nix_after = next(i for i in scan_after["items"] if i["id"] == "nixGc")
        self.assertEqual(nix_after["itemCount"], 0)
        self.assertEqual(nix_after["estimatedBytes"], 0)

    def test_nix_gc_realpath_booted_system_protection(self) -> None:
        prof_dir = self.root / "nix/var/nix/profiles"
        prof_dir.mkdir(parents=True)
        run_dir = self.root / "run"
        run_dir.mkdir(parents=True)

        # Real NixOS layout: /run/booted-system -> /nix/store/<hash>-nixos-system-booted
        # matching system-5-link -> /nix/store/<hash>-nixos-system-booted (no system-N-link in readlink)
        for gen, age in ((4, 40), (5, 30), (6, 20), (8, 3), (9, 2), (10, 1)):
            link = prof_dir / f"system-{gen}-link"
            os.symlink(f"/nix/store/abc{gen}-nixos-system", link)
            ts = time.time() - age * 86400
            os.utime(link, (ts, ts), follow_symlinks=False)
        os.symlink("system-10-link", prof_dir / "system")
        os.symlink("/nix/store/abc10-nixos-system", run_dir / "current-system")
        os.symlink("/nix/store/abc5-nixos-system", run_dir / "booted-system")

        # Under keep3: gens 8, 9, 10 kept by recency + gen 5 protected via realpath -> only 4 and 6 deletable
        rc_k3, scan_k3 = run_probe(["cleanup-scan", "--nix-policy", "keep3", *self._probe_sandbox_args()])
        self.assertEqual(rc_k3, 0)
        nix_k3 = next(i for i in scan_k3["items"] if i["id"] == "nixGc")
        self.assertEqual(nix_k3["itemCount"], 2)

        # Under 7d: older_than_cutoff=[4, 5, 6], [:-1]=[4, 5], excluding booted gen 5 -> only gen 4 deletable
        rc_7d, scan_7d = run_probe(["cleanup-scan", "--nix-policy", "7d", *self._probe_sandbox_args()])
        self.assertEqual(rc_7d, 0)
        nix_7d = next(i for i in scan_7d["items"] if i["id"] == "nixGc")
        self.assertEqual(nix_7d["itemCount"], 1)

        # Sandbox keep3 cleanup must preserve booted gen 5
        rc_exec, _ = run_cleanup(["--items", "nixGc", "--nix-policy", "keep3", "--execute", *self._sandbox_args()])
        self.assertEqual(rc_exec, 0)
        self.assertFalse((prof_dir / "system-4-link").is_symlink())
        self.assertTrue((prof_dir / "system-5-link").is_symlink())
        self.assertFalse((prof_dir / "system-6-link").is_symlink())
        self.assertTrue((prof_dir / "system-8-link").is_symlink())
        self.assertTrue((prof_dir / "system-9-link").is_symlink())
        self.assertTrue((prof_dir / "system-10-link").is_symlink())

    def test_target_user_uid_and_coredump_polkit_and_cmd_env_and_freed_bytes(self) -> None:
        from unittest import mock

        mod = self._load_cleanup_mod()
        ctx = mod.CleanupContext(home_dir=str(self.home), root_prefix=str(self.root))

        # 1. _target_user_uid under mocked root (pkexec)
        with mock.patch.object(mod.os, "getuid", return_value=0):
            with mock.patch.dict(mod.os.environ, {"PKEXEC_UID": "1000"}, clear=False):
                self.assertEqual(mod._target_user_uid(ctx), 1000)

            real_stat = os.stat

            def stat_uid(uid_val: int):
                def _inner(p, *a, **kw):
                    st = real_stat(p, *a, **kw)
                    return os.stat_result((st.st_mode, st.st_ino, st.st_dev, st.st_nlink, uid_val, *st[5:]))

                return _inner

            with (
                mock.patch.dict(mod.os.environ, {"PKEXEC_UID": ""}, clear=False),
                mock.patch.object(mod.os, "stat", side_effect=stat_uid(1001)),
            ):
                self.assertEqual(mod._target_user_uid(ctx), 1001)

            with (
                mock.patch.dict(mod.os.environ, {"PKEXEC_UID": "not-a-uid"}, clear=False),
                mock.patch.object(mod.os, "stat", side_effect=stat_uid(0)),
            ):
                self.assertEqual(mod._target_user_uid(ctx), 0)

        with mock.patch.object(mod.os, "getuid", return_value=1042):
            self.assertEqual(mod._target_user_uid(ctx), 1042)

        # 2. _coredump_needs_polkit: empty dir -> False, non-empty -> True
        cd_dir = self.root / "var/lib/systemd/coredump"
        cd_dir.mkdir(parents=True)
        self.assertFalse(mod._coredump_needs_polkit(ctx))
        write_bytes(cd_dir / "core.1", b"x")
        self.assertTrue(mod._coredump_needs_polkit(ctx))

        # 3. _system_cmd_env ensures NixOS system dirs and C locale
        env = mod._system_cmd_env({"PATH": "/usr/bin", "LANG": "ja_JP.UTF-8", "LC_ALL": "ja_JP.UTF-8"})
        self.assertEqual(env["LC_ALL"], "C")
        self.assertEqual(env["LANG"], "C")
        parts = env["PATH"].split(os.pathsep)
        self.assertIn("/run/current-system/sw/bin", parts)
        self.assertIn("/nix/var/nix/profiles/default/bin", parts)

        # 4. _parse_freed_bytes across nix-collect-garbage, journalctl, nix-store --optimise
        self.assertEqual(
            mod._parse_freed_bytes("123 store paths deleted, 456.78 MiB freed\n"),
            int(round(456.78 * 1024**2)),
        )
        self.assertEqual(
            mod._parse_freed_bytes("12 store paths deleted, 1.50 GiB freed\n"),
            int(round(1.50 * 1024**3)),
        )
        self.assertEqual(
            mod._parse_freed_bytes("5 store paths deleted, 512.00 KiB freed\n"),
            512 * 1024,
        )
        self.assertEqual(
            mod._parse_freed_bytes("1 store paths deleted, 1024 B freed\n"),
            1024,
        )
        self.assertEqual(
            mod._parse_freed_bytes(
                "Deleted archived journal /var/log/journal/abc/sys@1.journal (8.0M).\n"
                "Vacuuming done, freed 42.3M of archived journals from /var/log/journal/abc.\n"
            ),
            int(round(42.3 * 1024**2)),
        )
        self.assertEqual(
            mod._parse_freed_bytes("Vacuuming done, freed 1.5G of archived journals.\n"),
            int(round(1.5 * 1024**3)),
        )
        self.assertEqual(
            mod._parse_freed_bytes("Vacuuming done, freed 256.0K of archived journals.\n"),
            256 * 1024,
        )
        self.assertEqual(
            mod._parse_freed_bytes("Vacuuming done, freed 0B of archived journals.\n"),
            0,
        )
        self.assertEqual(
            mod._parse_freed_bytes("12.34 MiB freed by hard-linking 567 files\n"),
            int(round(12.34 * 1024**2)),
        )

        # 5. Real-host _exec_nix_gc / _exec_journal / _exec_nix_optimise report parsed freedBytes
        host_ctx = mod.CleanupContext(home_dir=str(self.home), root_prefix="")
        fake_gc_proc = mock.Mock(returncode=0, stdout="7 store paths deleted, 10.00 MiB freed\n", stderr="")
        with (
            mock.patch.object(mod, "_find_system_cmd", return_value="/run/current-system/sw/bin/nix-collect-garbage"),
            mock.patch.object(mod.subprocess, "run", return_value=fake_gc_proc) as run_mock,
        ):
            freed, count, _ = mod._exec_nix_gc(host_ctx, "7d")
            self.assertEqual(freed, 10 * 1024**2)
            self.assertEqual(count, 7)
            self.assertEqual(run_mock.call_args.kwargs["env"]["LC_ALL"], "C")

        fake_opt_proc = mock.Mock(returncode=0, stdout="2.50 MiB freed by hard-linking 15 files\n", stderr="")
        with (
            mock.patch.object(mod, "_find_system_cmd", return_value="/run/current-system/sw/bin/nix-store"),
            mock.patch.object(mod.subprocess, "run", return_value=fake_opt_proc),
        ):
            freed, count, _ = mod._exec_nix_optimise(host_ctx)
            self.assertEqual(freed, int(round(2.5 * 1024**2)))
            self.assertEqual(count, 15)


def load_android_ctl_module():
    """Load helpers/android-ctl (or the pre-rename helpers/droidloom-uninstall)."""
    for name in ("android-ctl", "droidloom-uninstall"):
        path = REPO_ROOT / "helpers" / name
        if not path.is_file():
            continue
        loader = importlib.machinery.SourceFileLoader("pale_flint_android_ctl", str(path))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        module = importlib.util.module_from_spec(spec)
        loader.exec_module(module)
        return module
    raise unittest.SkipTest("helpers/android-ctl (or helpers/droidloom-uninstall) not found")


class FakeWaydroid:
    """Configurable stand-in for the ``waydroid`` and ``systemctl`` binaries."""

    RUNNING = "Session:\tRUNNING\nContainer:\tRUNNING\n"
    STOPPED = "Session:\tSTOPPED\nContainer:\tRUNNING\n"

    def __init__(
        self,
        *,
        status_text: str | None = None,
        container: str = "active",
        props: dict[str, str] | None = None,
        fail_on: tuple[str, ...] = (),
        session_start_works: bool = True,
    ) -> None:
        self.status_text = self.RUNNING if status_text is None else status_text
        self.container = container
        self.props = dict(props or {})
        self.fail_on = tuple(fail_on)
        self.session_start_works = session_start_works
        self.calls: list[list[str]] = []
        self.popen_calls: list[list[str]] = []
        self.popen_kwargs: list[dict] = []

    @staticmethod
    def _result(returncode: int, stdout: str = "", stderr: str = ""):
        return mock.Mock(returncode=returncode, stdout=stdout, stderr=stderr)

    def run(self, argv, **kwargs):
        argv = list(argv)
        self.calls.append(argv)
        joined = " ".join(argv)
        for needle in self.fail_on:
            if needle in joined:
                return self._result(1, "", f"boom: {joined}")
        if argv[:2] == ["systemctl", "is-active"]:
            return self._result(0 if self.container == "active" else 3, self.container + "\n")
        if argv[:2] == ["waydroid", "status"]:
            return self._result(0, self.status_text)
        if argv[:3] == ["waydroid", "prop", "get"]:
            return self._result(0, self.props.get(argv[3], "") + "\n")
        if argv[:3] == ["waydroid", "prop", "set"]:
            self.props[argv[3]] = argv[4]
            return self._result(0)
        if argv[:3] == ["waydroid", "session", "stop"]:
            self.status_text = self.STOPPED
            return self._result(0)
        if argv[:3] in (["waydroid", "app", "launch"], ["waydroid", "app", "remove"]):
            return self._result(0)
        return self._result(1, "", f"unexpected argv: {argv}")

    def popen(self, argv, **kwargs):
        argv = list(argv)
        self.popen_calls.append(argv)
        self.popen_kwargs.append(dict(kwargs))
        if self.session_start_works and argv[:3] == ["waydroid", "session", "start"]:
            self.status_text = self.RUNNING
        return mock.Mock(pid=4242)


class AndroidCtlTests(unittest.TestCase):
    """Mocked-subprocess tests for pale-flint-android-ctl (Waydroid native)."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.mod = load_android_ctl_module()

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="android-ctl-test-")
        self.tmp = Path(self._tmp.name)
        self.log_path = self.tmp / "waydroid-session.log"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _args(self, **overrides) -> argparse.Namespace:
        base = {
            "json": True,
            "timeout": 0.5,
            "multi_windows": None,
            "display_preset": None,
            "width": None,
            "height": None,
        }
        base.update(overrides)
        return argparse.Namespace(**base)

    def _invoke(self, func, args) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = func(args)
        return rc, out.getvalue(), err.getvalue()

    @contextlib.contextmanager
    def _env(self, fake: FakeWaydroid, *, installed: bool = True, initialized: bool = True):
        with (
            mock.patch.object(
                self.mod.shutil,
                "which",
                return_value="/usr/bin/waydroid" if installed else None,
            ),
            mock.patch.object(self.mod.os.path, "isfile", return_value=initialized),
            mock.patch.object(self.mod.subprocess, "run", side_effect=fake.run),
            mock.patch.object(self.mod.subprocess, "Popen", side_effect=fake.popen),
            mock.patch.object(self.mod, "_session_log_path", return_value=str(self.log_path)),
            mock.patch.object(self.mod.time, "sleep", return_value=None),
        ):
            yield fake

    def test_parse_waydroid_status(self) -> None:
        parse = self.mod.parse_waydroid_status
        self.assertEqual(parse("Session:\tRUNNING\nContainer:\tRUNNING\n"), (True, True))
        self.assertEqual(parse("Session:\tSTOPPED\nContainer:\tRUNNING\n"), (False, True))
        self.assertEqual(parse("session: running\n"), (True, False))
        self.assertEqual(parse("Container:\tRUNNING\n"), (False, True))
        self.assertEqual(parse(""), (False, False))

    def test_validate_package(self) -> None:
        validate = self.mod.validate_package
        self.assertEqual(validate("com.example.app"), "com.example.app")
        self.assertEqual(validate("  com.example.app  "), "com.example.app")
        self.assertEqual(validate("com.example_app-1.2"), "com.example_app-1.2")
        for bad in ("", "   ", "-evil", "com.example/x", "com ex", "a" * 256, "com.app;rm -rf /"):
            with self.assertRaises(ValueError):
                validate(bad)

    def test_display_presets_and_specs(self) -> None:
        self.assertEqual(
            self.mod.DISPLAY_PRESETS,
            {"native": (0, 0), "balanced": (2400, 1602), "performance": (1600, 1068)},
        )
        self.assertEqual(self.mod.parse_display_spec("native"), (0, 0))
        self.assertEqual(self.mod.parse_display_spec("balanced"), (2400, 1602))
        self.assertEqual(self.mod.parse_display_spec("performance"), (1600, 1068))
        self.assertEqual(self.mod.parse_display_spec("1920x1080"), (1920, 1080))
        self.assertEqual(self.mod.parse_display_spec(" 1920X1080 "), (1920, 1080))
        for bad in ("", "0x1080", "1920x0", "1920", "huge", "-1x5", "1920x"):
            with self.assertRaises(ValueError):
                self.mod.parse_display_spec(bad)
        self.assertEqual(self.mod.infer_display_preset(0, 0), "native")
        self.assertEqual(self.mod.infer_display_preset(2400, 1602), "balanced")
        self.assertEqual(self.mod.infer_display_preset(1600, 1068), "performance")
        self.assertEqual(self.mod.infer_display_preset(1280, 720), "custom")

    def test_cmd_status_running(self) -> None:
        fake = FakeWaydroid(
            props={
                "persist.waydroid.multi_windows": "true",
                "persist.waydroid.width": "2400",
                "persist.waydroid.height": "1602",
            }
        )
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_status, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["installed"])
        self.assertTrue(payload["initialized"])
        self.assertTrue(payload["containerRunning"])
        self.assertTrue(payload["sessionRunning"])
        self.assertTrue(payload["running"])
        self.assertEqual(payload["statusText"], "Running")
        self.assertTrue(payload["multiWindows"])
        self.assertEqual(payload["displayPreset"], "balanced")
        self.assertEqual(payload["width"], 2400)
        self.assertEqual(payload["height"], 1602)
        self.assertEqual(payload["running"], payload["sessionRunning"])

    def test_cmd_status_not_installed(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake, installed=False):
            rc, out, _err = self._invoke(self.mod.cmd_status, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertFalse(payload["installed"])
        self.assertFalse(payload["initialized"])
        self.assertFalse(payload["running"])
        self.assertEqual(payload["statusText"], "Not installed")
        self.assertEqual(fake.calls, [])

    def test_cmd_status_not_initialized(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake, initialized=False):
            rc, out, _err = self._invoke(self.mod.cmd_status, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["installed"])
        self.assertFalse(payload["initialized"])
        self.assertEqual(payload["statusText"], "Not initialized")
        self.assertNotIn(["waydroid", "status"], fake.calls)

    def test_cmd_status_stopped(self) -> None:
        fake = FakeWaydroid(status_text=FakeWaydroid.STOPPED)
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_status, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["containerRunning"])
        self.assertFalse(payload["sessionRunning"])
        self.assertFalse(payload["running"])
        self.assertEqual(payload["statusText"], "Stopped")
        self.assertEqual(payload["displayPreset"], "native")

    def test_cmd_start_spawns_session_and_applies_props(self) -> None:
        fake = FakeWaydroid(status_text=FakeWaydroid.STOPPED)
        with self._env(fake):
            rc, out, _err = self._invoke(
                self.mod.cmd_start,
                self._args(multi_windows=True, display_preset="balanced"),
            )
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["started"])
        self.assertTrue(payload["running"])
        self.assertEqual(payload["displayPreset"], "balanced")
        self.assertEqual(payload["width"], 2400)
        self.assertEqual(payload["height"], 1602)
        self.assertEqual(payload["logPath"], str(self.log_path))
        self.assertEqual(fake.popen_calls, [["waydroid", "session", "start"]])
        self.assertTrue(fake.popen_kwargs[0]["start_new_session"])
        self.assertEqual(fake.popen_kwargs[0]["stderr"], subprocess.STDOUT)
        self.assertEqual(fake.props["persist.waydroid.multi_windows"], "true")
        self.assertEqual(fake.props["persist.waydroid.uevent"], "true")
        self.assertEqual(fake.props["persist.waydroid.width"], "2400")
        self.assertEqual(fake.props["persist.waydroid.height"], "1602")

    def test_cmd_start_already_running_skips_spawn(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertFalse(payload["started"])
        self.assertEqual(fake.popen_calls, [])
        self.assertEqual(fake.props["persist.waydroid.uevent"], "true")
        self.assertNotIn("persist.waydroid.width", fake.props)

    def test_cmd_start_rejects_bad_inputs(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake, installed=False):
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args())
            self.assertEqual(rc, 1)
            self.assertFalse(json.loads(out)["ok"])
        with self._env(fake, initialized=False):
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args())
            self.assertEqual(rc, 1)
            self.assertIn("not initialized", json.loads(out)["error"])
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args(display_preset="ultra"))
            self.assertEqual(rc, 2)
            self.assertIn("display preset", json.loads(out)["error"])
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args(width="1920"))
            self.assertEqual(rc, 2)
            self.assertIn("--height", json.loads(out)["error"])
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args(width="-5", height="1080"))
            self.assertEqual(rc, 2)

    def test_cmd_start_times_out_when_session_never_starts(self) -> None:
        fake = FakeWaydroid(status_text=FakeWaydroid.STOPPED, session_start_works=False)
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_start, self._args(timeout=0.05))
        self.assertEqual(rc, 1)
        payload = json.loads(out)
        self.assertFalse(payload["ok"])
        self.assertIn("did not reach RUNNING", payload["error"])

    def test_cmd_stop(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_stop, self._args())
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["stopped"])
        self.assertFalse(payload["sessionRunning"])
        self.assertIn(["waydroid", "session", "stop"], fake.calls)

    def test_cmd_stop_failure_is_reported(self) -> None:
        fake = FakeWaydroid(fail_on=("session stop",))
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_stop, self._args())
        self.assertEqual(rc, 1)
        self.assertFalse(json.loads(out)["ok"])

    def test_cmd_launch(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_launch, self._args(package="com.example.app"))
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertEqual(payload["package"], "com.example.app")
        self.assertTrue(payload["launched"])
        self.assertIn(["waydroid", "app", "launch", "com.example.app"], fake.calls)

    def test_cmd_launch_starts_stopped_session(self) -> None:
        fake = FakeWaydroid(status_text=FakeWaydroid.STOPPED)
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_launch, self._args(package="com.example.app"))
        self.assertEqual(rc, 0)
        self.assertIn(["waydroid", "session", "start"], fake.popen_calls)
        self.assertIn(["waydroid", "app", "launch", "com.example.app"], fake.calls)

    def test_cmd_launch_rejects_bad_package(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_launch, self._args(package="-oops"))
        self.assertEqual(rc, 2)
        self.assertFalse(json.loads(out)["ok"])
        self.assertEqual(fake.calls, [])

    def test_cmd_remove(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_remove, self._args(package="com.example.app"))
        self.assertEqual(rc, 0)
        payload = json.loads(out)
        self.assertTrue(payload["removed"])
        self.assertIn(["waydroid", "app", "remove", "com.example.app"], fake.calls)

    def test_cmd_remove_rejects_bad_package(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, _out, _err = self._invoke(self.mod.cmd_remove, self._args(package="com/app"))
        self.assertEqual(rc, 2)
        self.assertEqual(fake.calls, [])

    def test_cmd_set_display_presets_and_custom(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_set_display, self._args(spec="performance"))
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(out)["displayPreset"], "performance")
            self.assertEqual(fake.props["persist.waydroid.width"], "1600")
            self.assertEqual(fake.props["persist.waydroid.height"], "1068")

            rc, out, _err = self._invoke(self.mod.cmd_set_display, self._args(spec="1280x720"))
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(out)["displayPreset"], "custom")
            self.assertEqual(fake.props["persist.waydroid.width"], "1280")
            self.assertEqual(fake.props["persist.waydroid.height"], "720")

            rc, out, _err = self._invoke(self.mod.cmd_set_display, self._args(spec="native"))
            self.assertEqual(rc, 0)
            self.assertEqual(json.loads(out)["displayPreset"], "native")
            self.assertEqual(fake.props["persist.waydroid.width"], "0")
            self.assertEqual(fake.props["persist.waydroid.height"], "0")

    def test_cmd_set_display_rejects_invalid_spec(self) -> None:
        fake = FakeWaydroid()
        with self._env(fake):
            rc, out, _err = self._invoke(self.mod.cmd_set_display, self._args(spec="big"))
        self.assertEqual(rc, 2)
        self.assertFalse(json.loads(out)["ok"])
        self.assertEqual(fake.calls, [])

    def test_cli_parser_wires_subcommands(self) -> None:
        parser = self.mod.build_parser()
        args = parser.parse_args(["status", "--json"])
        self.assertEqual(args.command, "status")
        self.assertTrue(args.json)
        self.assertIs(args.func, self.mod.cmd_status)

        args = parser.parse_args(["--json", "set-display", "native"])
        self.assertTrue(args.json)
        self.assertEqual(args.spec, "native")

        args = parser.parse_args(
            ["start", "--no-multi-windows", "--display-preset", "balanced", "--timeout", "3"]
        )
        self.assertFalse(args.multi_windows)
        self.assertEqual(args.display_preset, "balanced")
        self.assertEqual(args.timeout, 3.0)

        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            parser.parse_args(["bogus-command"])


if __name__ == "__main__":
    unittest.main()
