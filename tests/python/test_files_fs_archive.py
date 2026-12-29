#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit & adversarial security tests for helpers/files-fs and helpers/files-archive.

All destructive and archive tests run strictly inside isolated tempfile sandboxes.
"""

from __future__ import annotations

import hashlib
import io
import json
import os
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
FS_BIN = REPO_ROOT / "helpers" / "files-fs"
ARC_BIN = REPO_ROOT / "helpers" / "files-archive"

HAS_7ZZ = bool(shutil.which("7zz") or shutil.which("7z"))
REQUIRE_7ZZ = os.environ.get("PALE_FLINT_REQUIRE_7ZZ") == "1"


def run_json(bin_path: Path, args: list[str], env: dict[str, str] | None = None) -> tuple[int, dict]:
    proc = subprocess.run(
        [sys.executable, str(bin_path), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )
    data = json.loads(proc.stdout) if proc.stdout.strip() else {}
    return proc.returncode, data


def run_ndjson(bin_path: Path, args: list[str], env: dict[str, str] | None = None) -> tuple[int, list[dict]]:
    proc = subprocess.run(
        [sys.executable, str(bin_path), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )
    events = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
    return proc.returncode, events


def make_minimal_png(width: int, height: int) -> bytes:
    """Create a valid PNG header + IHDR chunk sufficient for header dimension parsing."""
    ihdr_data = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    ihdr_chunk = struct.pack(">I", len(ihdr_data)) + b"IHDR" + ihdr_data + b"\x00\x00\x00\x00"
    return b"\x89PNG\r\n\x1a\n" + ihdr_chunk


class FilesFsTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="files-fs-test-")
        self.root = Path(self._tmp.name)
        self.home = self.root / "home"
        self.trash = self.root / "trash"
        self.ssh_cfg = self.home / ".ssh" / "config"
        self.home.mkdir(parents=True)
        (self.home / "Downloads").mkdir()
        (self.home / "Documents").mkdir()
        (self.home / "workspace").mkdir()
        (self.home / "DroidLoom").mkdir()
        # Waydroid exposes the Android /sdcard share here.
        (self.home / ".local/share/waydroid/data/media/0").mkdir(parents=True)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _base(self) -> list[str]:
        return [
            "--home",
            str(self.home),
            "--trash-dir",
            str(self.trash),
            "--ssh-config",
            str(self.ssh_cfg),
        ]

    def test_places(self) -> None:
        rc, data = run_json(FS_BIN, [*self._base(), "places"])
        self.assertEqual(rc, 0)
        self.assertTrue(data["ok"])
        self.assertEqual(data["home"], str(self.home))
        self.assertEqual(data["workspace"], str(self.home / "workspace"))
        place_ids = {p["id"] for p in data["places"]}
        self.assertTrue({"home", "downloads", "documents", "workspace"}.issubset(place_ids))
        # Android share: Waydroid exposes /sdcard at
        # ~/.local/share/waydroid/data/media/0 (PALE_FLINT_FILES_ANDROID_DIR),
        # while older DroidLoom builds used ~/DroidLoom.
        android_places = {
            "droidloom": self.home / "DroidLoom",
            "android": self.home / ".local/share/waydroid/data/media/0",
        }
        paths = {p["id"]: p["path"] for p in data["places"]}
        resolved = {pid: paths[pid] for pid in android_places if pid in paths}
        self.assertTrue(resolved, f"no Android share place reported in {sorted(paths)}")
        for pid, reported in resolved.items():
            self.assertEqual(reported, str(android_places[pid]))
        self.assertEqual(data["trash"]["uri"], "trash:///")
        self.assertEqual(data["trash"]["count"], 0)

    def test_list_stat_preview_sha256(self) -> None:
        docs = self.home / "Documents"
        (docs / ".secret").write_text("hidden", encoding="utf-8")
        txt = docs / "notes.md"
        txt.write_text("hello world\nline 2\n", encoding="utf-8")
        bin_f = docs / "data.bin"
        bin_f.write_bytes(b"\x00\x01\x02\xff\xfe")
        png_f = docs / "shot.png"
        png_f.write_bytes(make_minimal_png(1280, 720))
        arc_f = docs / "bundle.tar.zst"
        arc_f.write_bytes(b"placeholder")

        # List without hidden
        rc, data = run_json(FS_BIN, [*self._base(), "list", "--path", str(docs)])
        self.assertEqual(rc, 0)
        names = {e["name"] for e in data["entries"]}
        self.assertNotIn(".secret", names)
        self.assertIn("notes.md", names)
        by_name = {e["name"]: e for e in data["entries"]}
        self.assertTrue(by_name["bundle.tar.zst"]["isArchive"])
        self.assertEqual(by_name["bundle.tar.zst"]["archiveFormat"], "tar.zst")
        self.assertEqual(by_name["shot.png"]["kind"], "image")

        # List with hidden
        rc, data_h = run_json(FS_BIN, [*self._base(), "list", "--path", str(docs), "--show-hidden"])
        self.assertEqual(rc, 0)
        self.assertIn(".secret", {e["name"] for e in data_h["entries"]})

        # Stat
        rc, st = run_json(FS_BIN, [*self._base(), "stat", "--path", str(txt)])
        self.assertEqual(rc, 0)
        self.assertEqual(st["sizeBytes"], len("hello world\nline 2\n"))
        self.assertTrue(st["readable"])

        # Preview text
        rc, pv_txt = run_json(FS_BIN, [*self._base(), "preview", "--path", str(txt)])
        self.assertEqual(rc, 0)
        self.assertEqual(pv_txt["previewKind"], "text")
        self.assertIn("hello world", pv_txt["text"])
        self.assertEqual(pv_txt["lineCount"], 2)

        # Preview binary rejected
        rc, pv_bin = run_json(FS_BIN, [*self._base(), "preview", "--path", str(bin_f)])
        self.assertEqual(rc, 0)
        self.assertEqual(pv_bin["previewKind"], "binary")
        self.assertEqual(pv_bin["text"], "")

        # Preview PNG dimensions
        rc, pv_png = run_json(FS_BIN, [*self._base(), "preview", "--path", str(png_f)])
        self.assertEqual(rc, 0)
        self.assertEqual(pv_png["previewKind"], "image")
        self.assertEqual(pv_png["imageWidth"], 1280)
        self.assertEqual(pv_png["imageHeight"], 720)
        self.assertEqual(pv_png["imageFormat"], "png")

        # SHA-256
        rc, sha = run_json(FS_BIN, [*self._base(), "sha256", "--path", str(txt)])
        self.assertEqual(rc, 0)
        expected = hashlib.sha256(txt.read_bytes()).hexdigest()
        self.assertEqual(sha["sha256"], expected)

    def test_mkdir_touch_rename_and_traversal_rejection(self) -> None:
        sub = self.home / "newdir"
        rc, d = run_json(FS_BIN, [*self._base(), "mkdir", "--path", str(sub)])
        self.assertEqual(rc, 0)
        self.assertTrue(sub.is_dir())

        f = sub / "alpha.txt"
        rc, _ = run_json(FS_BIN, [*self._base(), "touch", "--path", str(f)])
        self.assertEqual(rc, 0)
        self.assertTrue(f.is_file())

        # Reject traversal and slashes in rename
        for bad in ("../evil", "a/b", "..", ".", ""):
            rc, err = run_json(FS_BIN, [*self._base(), "rename", "--src", str(f), "--name", bad])
            self.assertNotEqual(rc, 0)
            self.assertFalse(err["ok"])

        # Valid rename
        rc, ren = run_json(FS_BIN, [*self._base(), "rename", "--src", str(f), "--name", "beta.txt"])
        self.assertEqual(rc, 0)
        self.assertTrue((sub / "beta.txt").is_file())
        self.assertFalse(f.exists())

    def test_copy_move_conflicts_and_self_copy_guard(self) -> None:
        src_dir = self.home / "src"
        dst_dir = self.home / "dst"
        src_dir.mkdir()
        dst_dir.mkdir()

        a = src_dir / "file.txt"
        a.write_text("from-src", encoding="utf-8")
        existing = dst_dir / "file.txt"
        existing.write_text("original", encoding="utf-8")

        # conflict=ask -> emits conflict, does not overwrite
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "copy", "--src", str(a), "--dst", str(dst_dir), "--conflict", "ask"])
        self.assertEqual(rc, 0)
        self.assertTrue(any(e["event"] == "conflict" for e in evs))
        self.assertEqual(existing.read_text(encoding="utf-8"), "original")

        # conflict=skip -> skips without overwriting
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "copy", "--src", str(a), "--dst", str(dst_dir), "--conflict", "skip"])
        self.assertEqual(rc, 0)
        self.assertEqual(existing.read_text(encoding="utf-8"), "original")

        # conflict=rename -> creates file (2).txt
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "copy", "--src", str(a), "--dst", str(dst_dir), "--conflict", "rename"])
        self.assertEqual(rc, 0)
        renamed = dst_dir / "file (2).txt"
        self.assertTrue(renamed.is_file())
        self.assertEqual(renamed.read_text(encoding="utf-8"), "from-src")

        # conflict=overwrite -> overwrites original
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "copy", "--src", str(a), "--dst", str(dst_dir), "--conflict", "overwrite"])
        self.assertEqual(rc, 0)
        self.assertEqual(existing.read_text(encoding="utf-8"), "from-src")

        # Self-copy guard: refuse copying dir into itself or child
        child = src_dir / "child"
        child.mkdir()
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "copy", "--src", str(src_dir), "--dst", str(child)])
        self.assertNotEqual(rc, 0)
        done = [e for e in evs if e["event"] == "done"][-1]
        self.assertTrue(len(done["errors"]) > 0)

        # Move
        b = src_dir / "move_me.txt"
        b.write_text("moving", encoding="utf-8")
        rc, evs = run_ndjson(FS_BIN, [*self._base(), "move", "--src", str(b), "--dst", str(dst_dir)])
        self.assertEqual(rc, 0)
        self.assertFalse(b.exists())
        self.assertEqual((dst_dir / "move_me.txt").read_text(encoding="utf-8"), "moving")

    def test_freedesktop_trash_restore_empty_and_permanent_delete_guards(self) -> None:
        f = self.home / "Documents" / "report 2026.txt"
        f.write_text("important", encoding="utf-8")

        # Trash
        rc, tr = run_json(FS_BIN, [*self._base(), "trash", "--path", str(f)])
        self.assertEqual(rc, 0)
        self.assertFalse(f.exists())
        trash_name = tr["trashed"][0]["trashName"]

        # List trash:///
        rc, tlist = run_json(FS_BIN, [*self._base(), "list", "--path", "trash:///"])
        self.assertEqual(rc, 0)
        self.assertEqual(len(tlist["entries"]), 1)
        self.assertEqual(tlist["entries"][0]["origPath"], str(f))
        self.assertTrue(tlist["entries"][0]["deletionDate"])

        # Restore
        rc, rest = run_json(FS_BIN, [*self._base(), "restore", "--name", trash_name])
        self.assertEqual(rc, 0)
        self.assertTrue(f.is_file())
        self.assertEqual(f.read_text(encoding="utf-8"), "important")

        # Trash again & empty-trash
        rc, _ = run_json(FS_BIN, [*self._base(), "trash", "--path", str(f)])
        self.assertEqual(rc, 0)
        rc, emp = run_json(FS_BIN, [*self._base(), "empty-trash"])
        self.assertEqual(rc, 0)
        self.assertEqual(emp["removedCount"], 1)

        # delete-permanent guards: empty token, /, $HOME
        victim = self.home / "victim.txt"
        victim.write_text("bye", encoding="utf-8")
        rc, _ = run_json(FS_BIN, [*self._base(), "delete-permanent", "--path", str(victim), "--confirm-token", "   "])
        self.assertNotEqual(rc, 0)
        self.assertTrue(victim.exists())

        rc, _ = run_json(FS_BIN, [*self._base(), "delete-permanent", "--path", "/", "--confirm-token", "YES"])
        self.assertNotEqual(rc, 0)
        rc, _ = run_json(FS_BIN, [*self._base(), "delete-permanent", "--path", str(self.home), "--confirm-token", "YES"])
        self.assertNotEqual(rc, 0)

        # Valid delete-permanent
        rc, dp = run_json(FS_BIN, [*self._base(), "delete-permanent", "--path", str(victim), "--confirm-token", "CONFIRM-DELETE"])
        self.assertEqual(rc, 0)
        self.assertFalse(victim.exists())

    def test_search_and_ssh_hosts(self) -> None:
        sub = self.home / "workspace" / "proj"
        sub.mkdir(parents=True)
        (sub / "app.py").write_text("print(1)\n", encoding="utf-8")
        (sub / "readme.md").write_text("# hi\n", encoding="utf-8")
        (sub / ".hidden.py").write_text("x=1\n", encoding="utf-8")

        rc, evs = run_ndjson(
            FS_BIN,
            [*self._base(), "search", "--root", str(self.home / "workspace"), "--query", "app", "--recursive", "--kind", "code"],
        )
        self.assertEqual(rc, 0)
        matches = [e["entry"]["name"] for e in evs if e["event"] == "match"]
        self.assertEqual(matches, ["app.py"])

        # SSH config with Include and wildcards
        self.ssh_cfg.parent.mkdir(parents=True, exist_ok=True)
        conf_d = self.ssh_cfg.parent / "config.d"
        conf_d.mkdir()
        (conf_d / "attodao.conf").write_text(
            "Host attobox\n  HostName attobox.attodao.cc\n  User attodao\n  Port 2222\n",
            encoding="utf-8",
        )
        self.ssh_cfg.write_text(
            "Include config.d/*.conf\n"
            "Host *\n  ServerAliveInterval 60\n"
            "Host attodesk attofort *.internal\n"
            "  User ace\n"
            "Host attodesk\n"
            "  HostName attodesk.attodao.cc\n",
            encoding="utf-8",
        )
        rc, ssh_data = run_json(FS_BIN, [*self._base(), "ssh-hosts"])
        self.assertEqual(rc, 0)
        aliases = [h["alias"] for h in ssh_data["hosts"]]
        self.assertEqual(aliases, ["attobox", "attodesk", "attofort"])
        by_alias = {h["alias"]: h for h in ssh_data["hosts"]}
        self.assertEqual(by_alias["attobox"]["port"], 2222)
        self.assertEqual(by_alias["attodesk"]["hostName"], "attodesk.attodao.cc")
        self.assertEqual(by_alias["attodesk"]["user"], "ace")


class FilesArchiveTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="files-arc-test-")
        self.root = Path(self._tmp.name)
        self.sample = self.root / "sample"
        (self.sample / "nested" / "deep").mkdir(parents=True)
        (self.sample / "hello.txt").write_text("hello archive\n", encoding="utf-8")
        (self.sample / "nested" / "deep" / "code.py").write_text("x = 42\n", encoding="utf-8")
        (self.sample / "nested" / "pic.png").write_bytes(make_minimal_png(640, 480))
        # Junk files for --exclude-junk test
        (self.sample / ".DS_Store").write_bytes(b"junk")
        (self.sample / "Thumbs.db").write_bytes(b"junk")
        (self.sample / "temp.tmp").write_bytes(b"junk")
        (self.sample / "__pycache__").mkdir()
        (self.sample / "__pycache__" / "mod.pyc").write_bytes(b"junk")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _roundtrip_format(self, fmt: str, ext: str, password: str | None = None) -> None:
        out_arc = self.root / f"out_{fmt.replace('.', '_')}.{ext}"
        env = os.environ.copy()
        pw_args: list[str] = []
        if password:
            env["TEST_ARC_PW"] = password
            pw_args = ["--password-env", "TEST_ARC_PW"]

        # Create with --exclude-junk
        rc, evs = run_ndjson(
            ARC_BIN,
            [
                "create",
                "--output",
                str(out_arc),
                "--format",
                fmt,
                "--level",
                "fast",
                "--exclude-junk",
                *pw_args,
                "--src",
                str(self.sample),
            ],
            env=env,
        )
        self.assertEqual(rc, 0, f"create failed for {fmt}: {evs}")
        self.assertTrue(out_arc.is_file())

        # Inspect
        rc, insp = run_json(ARC_BIN, ["inspect", "--archive", str(out_arc), *pw_args], env=env)
        self.assertEqual(rc, 0, f"inspect failed for {fmt}: {insp}")
        self.assertEqual(insp["format"], fmt)
        self.assertEqual(insp["entryCount"], 3)  # junk excluded!
        self.assertFalse(insp["multiRoot"])
        self.assertEqual(insp["topLevelNames"], ["sample"])
        if password:
            self.assertTrue(insp["encrypted"])

        # List virtual nested directory
        rc, lst = run_json(ARC_BIN, ["list", "--archive", str(out_arc), "--inner", "sample/nested", *pw_args], env=env)
        self.assertEqual(rc, 0, f"list failed for {fmt}: {lst}")
        self.assertEqual(lst["parentInner"], "sample")
        names = {e["name"] for e in lst["entries"]}
        self.assertEqual(names, {"deep", "pic.png"})

        # Preview text & PNG inside archive
        rc, pv_txt = run_json(
            ARC_BIN,
            ["preview-entry", "--archive", str(out_arc), "--entry", "sample/nested/deep/code.py", *pw_args],
            env=env,
        )
        self.assertEqual(rc, 0, f"preview text failed for {fmt}: {pv_txt}")
        self.assertEqual(pv_txt["previewKind"], "text")
        self.assertIn("x = 42", pv_txt["text"])

        rc, pv_png = run_json(
            ARC_BIN,
            ["preview-entry", "--archive", str(out_arc), "--entry", "sample/nested/pic.png", *pw_args],
            env=env,
        )
        self.assertEqual(rc, 0, f"preview png failed for {fmt}: {pv_png}")
        self.assertEqual(pv_png["previewKind"], "image")
        self.assertEqual(pv_png["imageWidth"], 640)
        self.assertEqual(pv_png["imageHeight"], 480)

        # Partial extract
        partial_dst = self.root / f"partial_{fmt.replace('.', '_')}"
        rc, p_evs = run_ndjson(
            ARC_BIN,
            [
                "extract",
                "--archive",
                str(out_arc),
                "--dest",
                str(partial_dst),
                "--entries-json",
                json.dumps(["sample/hello.txt"]),
                *pw_args,
            ],
            env=env,
        )
        self.assertEqual(rc, 0, f"partial extract failed for {fmt}: {p_evs}")
        self.assertEqual((partial_dst / "sample" / "hello.txt").read_text(encoding="utf-8"), "hello archive\n")
        self.assertFalse((partial_dst / "sample" / "nested" / "deep" / "code.py").exists())

        # Full extract
        full_dst = self.root / f"full_{fmt.replace('.', '_')}"
        rc, f_evs = run_ndjson(
            ARC_BIN,
            ["extract", "--archive", str(out_arc), "--dest", str(full_dst), "--smart-folder", *pw_args],
            env=env,
        )
        self.assertEqual(rc, 0, f"full extract failed for {fmt}: {f_evs}")
        # Single-root archive with --smart-folder extracts directly into full_dst (not double-nested)
        self.assertEqual((full_dst / "sample" / "nested" / "deep" / "code.py").read_text(encoding="utf-8"), "x = 42\n")
        self.assertFalse((full_dst / "sample" / ".DS_Store").exists())

    def test_roundtrip_zip(self) -> None:
        self._roundtrip_format("zip", "zip")

    def test_roundtrip_tar_gz(self) -> None:
        self._roundtrip_format("tar.gz", "tar.gz")

    def test_roundtrip_tar_xz(self) -> None:
        self._roundtrip_format("tar.xz", "tar.xz")

    def test_roundtrip_tar_zst(self) -> None:
        self._roundtrip_format("tar.zst", "tar.zst")

    def test_roundtrip_7z_and_aes256(self) -> None:
        if not HAS_7ZZ:
            if REQUIRE_7ZZ:
                self.fail("7zz is required in CI/Nix gate (PALE_FLINT_REQUIRE_7ZZ=1) but not found")
            self.skipTest("7zz not installed in local shell")
        self._roundtrip_format("7z", "7z")
        self._roundtrip_format("7z", "7z", password="S3cur3-7z-Pass!")
        self._roundtrip_format("zip", "zip", password="S3cur3-Zip-Pass!")

    def test_smart_extract_multi_root(self) -> None:
        f1 = self.root / "one.txt"
        f2 = self.root / "two.txt"
        f1.write_text("1", encoding="utf-8")
        f2.write_text("2", encoding="utf-8")
        arc = self.root / "multi_bundle.zip"
        rc, _ = run_ndjson(
            ARC_BIN,
            ["create", "--output", str(arc), "--format", "zip", "--level", "fast", "--src", str(f1), "--src", str(f2)],
        )
        self.assertEqual(rc, 0)

        rc, insp = run_json(ARC_BIN, ["inspect", "--archive", str(arc)])
        self.assertEqual(rc, 0)
        self.assertTrue(insp["multiRoot"])

        dest = self.root / "smart_out"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(arc), "--dest", str(dest), "--smart-folder"])
        self.assertEqual(rc, 0)
        done = [e for e in evs if e["event"] == "done"][-1]
        self.assertEqual(done["outputDir"], str(dest / "multi_bundle"))
        self.assertTrue((dest / "multi_bundle" / "one.txt").is_file())
        self.assertTrue((dest / "multi_bundle" / "two.txt").is_file())

    def test_adversarial_zip_slip_rejected(self) -> None:
        # 1. Relative traversal ../escape.txt in zip
        evil_zip1 = self.root / "evil_rel.zip"
        with zipfile.ZipFile(evil_zip1, "w") as zf:
            zf.writestr("../escape.txt", "pwned")
        dest1 = self.root / "dest1"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(evil_zip1), "--dest", str(dest1)])
        self.assertEqual(rc, 2)
        self.assertFalse((self.root / "escape.txt").exists())

        # 2. Absolute path /tmp/evil.txt in zip
        evil_zip2 = self.root / "evil_abs.zip"
        with zipfile.ZipFile(evil_zip2, "w") as zf:
            zf.writestr("/tmp/evil_pf_test.txt", "pwned")
        dest2 = self.root / "dest2"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(evil_zip2), "--dest", str(dest2)])
        self.assertEqual(rc, 2)
        self.assertFalse(Path("/tmp/evil_pf_test.txt").exists())

        # 3. Relative traversal in tar.gz
        evil_tar = self.root / "evil_rel.tar.gz"
        with tarfile.open(evil_tar, "w:gz") as tf:
            info = tarfile.TarInfo(name="a/../../escape_tar.txt")
            data = b"pwned"
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))
        dest3 = self.root / "dest3"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(evil_tar), "--dest", str(dest3)])
        self.assertEqual(rc, 2)
        self.assertFalse((self.root / "escape_tar.txt").exists())

    def test_adversarial_symlink_escape_rejected(self) -> None:
        # 1. Relative symlink escaping extraction root
        evil_sym1 = self.root / "evil_sym_rel.tar.gz"
        with tarfile.open(evil_sym1, "w:gz") as tf:
            sym = tarfile.TarInfo(name="sub/escape_link")
            sym.type = tarfile.SYMTYPE
            sym.linkname = "../../../outside"
            tf.addfile(sym)
        dest1 = self.root / "sym_dest1"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(evil_sym1), "--dest", str(dest1)])
        self.assertEqual(rc, 2)
        self.assertFalse((dest1 / "sub" / "escape_link").exists())

        # 2. Absolute symlink target
        evil_sym2 = self.root / "evil_sym_abs.tar.gz"
        with tarfile.open(evil_sym2, "w:gz") as tf:
            sym = tarfile.TarInfo(name="etc_link")
            sym.type = tarfile.SYMTYPE
            sym.linkname = "/etc/passwd"
            tf.addfile(sym)
        dest2 = self.root / "sym_dest2"
        rc, evs = run_ndjson(ARC_BIN, ["extract", "--archive", str(evil_sym2), "--dest", str(dest2)])
        self.assertEqual(rc, 2)
        self.assertFalse((dest2 / "etc_link").exists())


if __name__ == "__main__":
    unittest.main()
