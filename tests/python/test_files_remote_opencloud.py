#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit & mock-server tests for Wave F2 pale-flint Files helpers:
- helpers/files-remote (SFTP, SMB, WebDAV + Secret Service + bookmarks)
- helpers/files-opencloud (OIDC PKCE, refresh rotation, LibreGraph Spaces/Shares, WebDAV, pin/unpin)
- helpers/files-sync (always-on two-way ETag sync + conflict copy preservation)
"""

from __future__ import annotations

import base64
import hashlib
import http.server
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any
from xml.sax.saxutils import escape as xml_escape

REPO_ROOT = Path(__file__).resolve().parents[2]
HELPER_REMOTE = REPO_ROOT / "helpers" / "files-remote"
HELPER_OPENCLOUD = REPO_ROOT / "helpers" / "files-opencloud"
HELPER_SYNC = REPO_ROOT / "helpers" / "files-sync"


def make_jwt(payload: dict[str, Any]) -> str:
    hdr = base64.urlsafe_b64encode(json.dumps({"alg": "none"}).encode()).decode().rstrip("=")
    body = base64.urlsafe_b64encode(json.dumps(payload).encode()).decode().rstrip("=")
    return f"{hdr}.{body}."


class MockOpenCloudState:
    def __init__(self, base_url: str) -> None:
        self.base_url = base_url
        self.lock = threading.Lock()
        self.refresh_calls = 0
        self.valid_tokens: set[str] = {"tok-initial", "basic-ok"}
        self.last_pkce_verifier = ""
        self.expected_challenge = ""
        self.token_seq = 0
        self.etag_seq = 0

        self.drives = [
            {
                "id": "personal$1",
                "name": "Personal",
                "driveType": "personal",
                "root": {"webDavUrl": f"{base_url}/dav/spaces/personal$1/"},
                "quota": {"used": 1024 * 1024 * 50, "total": 1024 * 1024 * 500, "remaining": 1024 * 1024 * 450},
            },
            {
                "id": "project$eng",
                "name": "Engineering",
                "driveType": "project",
                "root": {"webDavUrl": f"{base_url}/dav/spaces/project$eng/"},
                "quota": {"used": 1024 * 1024 * 10, "total": 1024 * 1024 * 200, "remaining": 1024 * 1024 * 190},
            },
            {
                "id": "shares$jail",
                "name": "Shared with me",
                "driveType": "mountpoint",
                "root": {"webDavUrl": f"{base_url}/dav/spaces/shares$jail/"},
                "quota": {"used": 0, "total": 0, "remaining": 0},
            },
        ]

        # drive_id -> rel_path -> {isDir, content: bytes, etag: str, itemId: str}
        self.fs: dict[str, dict[str, dict[str, Any]]] = {
            "personal$1": {
                "": {"isDir": True, "content": b"", "etag": "dir-root", "itemId": "item-root"},
                "Notes": {"isDir": True, "content": b"", "etag": "dir-notes", "itemId": "item-notes"},
                "Notes/plan.md": {
                    "isDir": False,
                    "content": b"# Initial Plan\nv1\n",
                    "etag": "etag-1",
                    "itemId": "item-plan",
                },
                "SyncFolder": {"isDir": True, "content": b"", "etag": "dir-sync", "itemId": "item-sync"},
                "SyncFolder/readme.txt": {
                    "isDir": False,
                    "content": b"hello sync\n",
                    "etag": "etag-sync-1",
                    "itemId": "item-readme",
                },
            },
            "project$eng": {
                "": {"isDir": True, "content": b"", "etag": "dir-eng", "itemId": "item-eng-root"},
                "spec.txt": {
                    "isDir": False,
                    "content": b"engineering spec\n",
                    "etag": "etag-eng-1",
                    "itemId": "item-eng-spec",
                },
            },
            "shares$jail": {
                "": {"isDir": True, "content": b"", "etag": "dir-sh", "itemId": "item-sh-root"},
            },
        }
        # (drive_id, item_id) -> list of permissions
        self.permissions: dict[tuple[str, str], list[dict[str, Any]]] = {}
        self.perm_seq = 0

    def next_etag(self) -> str:
        self.etag_seq += 1
        return f"etag-gen-{self.etag_seq}"

    def set_remote_file(self, drive_id: str, rel_path: str, content: bytes) -> str:
        with self.lock:
            etag = self.next_etag()
            self.fs.setdefault(drive_id, {})[rel_path] = {
                "isDir": False,
                "content": content,
                "etag": etag,
                "itemId": f"item-{rel_path.replace('/', '-')}",
            }
            return etag


def start_mock_opencloud_server() -> tuple[http.server.ThreadingHTTPServer, MockOpenCloudState, threading.Thread]:
    state_holder: list[MockOpenCloudState] = []

    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format: str, *args: Any) -> None:
            return

        def _send(self, status: int, body: bytes, content_type: str = "application/json", extra_headers: dict[str, str] | None = None) -> None:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            if extra_headers:
                for k, v in extra_headers.items():
                    self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)

        def _check_auth(self) -> bool:
            auth = self.headers.get("Authorization", "")
            if auth.startswith("Bearer "):
                tok = auth[7:].strip()
                return tok in state_holder[0].valid_tokens
            if auth.startswith("Basic "):
                return True
            return False

        def _parse_dav_path(self) -> tuple[str, str] | None:
            path = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path)
            prefix = "/dav/spaces/"
            if not path.startswith(prefix):
                return None
            rest = path[len(prefix) :]
            parts = rest.split("/", 1)
            drive_id = parts[0]
            rel = parts[1].strip("/") if len(parts) > 1 else ""
            return drive_id, rel

        def do_GET(self) -> None:
            st = state_holder[0]
            path = urllib.parse.urlsplit(self.path).path
            if path == "/.well-known/openid-configuration":
                doc = {
                    "issuer": st.base_url,
                    "authorization_endpoint": f"{st.base_url}/signin/v1/identifier/_/authorize",
                    "token_endpoint": f"{st.base_url}/konnect/v1/token",
                    "scopes_supported": ["openid", "offline_access", "profile", "email"],
                }
                self._send(200, json.dumps(doc).encode())
                return
            if path == "/config.json":
                # Real cloud.attodao.cc returns the browser SPA client "web" here.
                self._send(200, json.dumps({"openIdConnect": {"client_id": "web"}}).encode())
                return

            if not self._check_auth():
                self._send(401, b'{"error":"unauthorized"}')
                return

            if path == "/graph/v1.0/me/drives":
                self._send(200, json.dumps({"value": st.drives}).encode())
                return

            if path.startswith("/graph/v1beta1/drives/") and path.endswith("/permissions"):
                # /graph/v1beta1/drives/{drive_id}/items/{item_id}/permissions
                parts = [urllib.parse.unquote(p) for p in path.split("/")]
                drive_id = parts[4]
                item_id = parts[6]
                perms = st.permissions.get((drive_id, item_id), [])
                self._send(200, json.dumps({"value": perms}).encode())
                return

            dav = self._parse_dav_path()
            if dav is not None:
                drive_id, rel = dav
                with st.lock:
                    item = st.fs.get(drive_id, {}).get(rel)
                if not item or item["isDir"]:
                    self._send(404, b"Not Found", "text/plain")
                    return
                self._send(
                    200,
                    item["content"],
                    "application/octet-stream",
                    extra_headers={"ETag": f'"{item["etag"]}"'},
                )
                return

            self._send(404, b'{"error":"not_found"}')

        def do_POST(self) -> None:
            st = state_holder[0]
            path = urllib.parse.urlsplit(self.path).path
            length = int(self.headers.get("Content-Length") or "0")
            body = self.rfile.read(length) if length > 0 else b""

            if path == "/konnect/v1/token":
                qs = urllib.parse.parse_qs(body.decode("utf-8"))
                grant = (qs.get("grant_type") or [""])[0]
                if grant == "authorization_code":
                    verifier = (qs.get("code_verifier") or [""])[0]
                    if not verifier:
                        self._send(400, b'{"error":"missing_code_verifier"}')
                        return
                    st.last_pkce_verifier = verifier
                    st.token_seq += 1
                    acc = f"tok-access-{st.token_seq}"
                    ref = f"tok-refresh-{st.token_seq}"
                    st.valid_tokens.add(acc)
                    resp = {
                        "access_token": acc,
                        "refresh_token": ref,
                        "expires_in": 3600,
                        "token_type": "Bearer",
                        "id_token": make_jwt({"preferred_username": "attodao", "email": "attodao@example.test"}),
                    }
                    self._send(200, json.dumps(resp).encode())
                    return
                if grant == "refresh_token":
                    st.refresh_calls += 1
                    st.token_seq += 1
                    acc = f"tok-access-{st.token_seq}"
                    ref = f"tok-refresh-{st.token_seq}"
                    st.valid_tokens.add(acc)
                    resp = {
                        "access_token": acc,
                        "refresh_token": ref,
                        "expires_in": 3600,
                        "token_type": "Bearer",
                    }
                    self._send(200, json.dumps(resp).encode())
                    return
                self._send(400, b'{"error":"unsupported_grant_type"}')
                return

            if not self._check_auth():
                self._send(401, b'{"error":"unauthorized"}')
                return

            if path.startswith("/graph/v1beta1/drives/") and path.endswith("/createLink"):
                parts = [urllib.parse.unquote(p) for p in path.split("/")]
                drive_id = parts[4]
                item_id = parts[6]
                req = json.loads(body.decode("utf-8") or "{}")
                if not req.get("password"):
                    self._send(400, b'{"error":"public share link must have a password"}')
                    return
                st.perm_seq += 1
                perm_id = f"perm-{st.perm_seq}"
                perm = {
                    "id": perm_id,
                    "hasPassword": True,
                    "expirationDateTime": req.get("expirationDateTime", ""),
                    "link": {
                        "type": req.get("type", "view"),
                        "webUrl": f"{st.base_url}/s/{perm_id}",
                    },
                }
                st.permissions.setdefault((drive_id, item_id), []).append(perm)
                self._send(200, json.dumps(perm).encode())
                return

            self._send(404, b'{"error":"not_found"}')

        def do_PROPFIND(self) -> None:
            st = state_holder[0]
            if not self._check_auth():
                self._send(401, b"Unauthorized", "text/plain")
                return
            length = int(self.headers.get("Content-Length") or "0")
            if length > 0:
                self.rfile.read(length)
            dav = self._parse_dav_path()
            if dav is None:
                self._send(404, b"Not Found", "text/plain")
                return
            drive_id, rel = dav
            depth = self.headers.get("Depth", "1")
            with st.lock:
                drive_fs = st.fs.get(drive_id, {})
                if rel not in drive_fs:
                    self._send(404, b"Not Found", "text/plain")
                    return
                matched: list[tuple[str, dict[str, Any]]] = [(rel, drive_fs[rel])]
                if depth != "0" and drive_fs[rel]["isDir"]:
                    prefix = f"{rel}/" if rel else ""
                    for k, v in sorted(drive_fs.items()):
                        if k == rel or not k:
                            continue
                        if prefix:
                            if k.startswith(prefix) and "/" not in k[len(prefix) :]:
                                matched.append((k, v))
                        else:
                            if "/" not in k:
                                matched.append((k, v))

            xml_parts = ['<?xml version="1.0" encoding="utf-8"?><d:multistatus xmlns:d="DAV:" xmlns:oc="http://owncloud.org/ns">']
            for k, v in matched:
                href = f"/dav/spaces/{urllib.parse.quote(drive_id, safe='!')}" + (f"/{urllib.parse.quote(k, safe='/')}" if k else "/")
                res_type = "<d:collection/>" if v["isDir"] else ""
                size_val = 0 if v["isDir"] else len(v["content"])
                xml_parts.append(
                    f"<d:response><d:href>{xml_escape(href)}</d:href>"
                    f"<d:propstat><d:prop>"
                    f"<d:getlastmodified>Tue, 23 Dec 2026 12:00:00 GMT</d:getlastmodified>"
                    f"<d:getcontentlength>{size_val}</d:getcontentlength>"
                    f"<d:getetag>\"{xml_escape(v['etag'])}\"</d:getetag>"
                    f"<d:resourcetype>{res_type}</d:resourcetype>"
                    f"<oc:id>{xml_escape(v['itemId'])}</oc:id>"
                    f"<oc:permissions>RGDNVW</oc:permissions>"
                    f"</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>"
                )
            xml_parts.append("</d:multistatus>")
            self._send(207, "".join(xml_parts).encode("utf-8"), "application/xml; charset=utf-8")

        def do_PUT(self) -> None:
            st = state_holder[0]
            if not self._check_auth():
                self._send(401, b"Unauthorized", "text/plain")
                return
            dav = self._parse_dav_path()
            if dav is None:
                self._send(404, b"Not Found", "text/plain")
                return
            drive_id, rel = dav
            length = int(self.headers.get("Content-Length") or "0")
            data = self.rfile.read(length) if length > 0 else b""
            if_match = (self.headers.get("If-Match") or "").strip().strip('"')
            with st.lock:
                drive_fs = st.fs.setdefault(drive_id, {})
                existing = drive_fs.get(rel)
                if if_match and existing and existing["etag"] != if_match:
                    self._send(412, b"Precondition Failed", "text/plain")
                    return
                new_etag = st.next_etag()
                drive_fs[rel] = {
                    "isDir": False,
                    "content": data,
                    "etag": new_etag,
                    "itemId": existing["itemId"] if existing else f"item-{rel.replace('/', '-')}",
                }
            self._send(201, b"", "text/plain", extra_headers={"ETag": f'"{new_etag}"'})

        def do_MKCOL(self) -> None:
            st = state_holder[0]
            if not self._check_auth():
                self._send(401, b"Unauthorized", "text/plain")
                return
            dav = self._parse_dav_path()
            if dav is None:
                self._send(404, b"Not Found", "text/plain")
                return
            drive_id, rel = dav
            with st.lock:
                st.fs.setdefault(drive_id, {})[rel] = {
                    "isDir": True,
                    "content": b"",
                    "etag": st.next_etag(),
                    "itemId": f"dir-{rel.replace('/', '-')}",
                }
            self._send(201, b"", "text/plain")

        def do_MOVE(self) -> None:
            st = state_holder[0]
            if not self._check_auth():
                self._send(401, b"Unauthorized", "text/plain")
                return
            dav = self._parse_dav_path()
            if dav is None:
                self._send(404, b"Not Found", "text/plain")
                return
            drive_id, src_rel = dav
            dest_hdr = self.headers.get("Destination", "")
            dest_path = urllib.parse.unquote(urllib.parse.urlsplit(dest_hdr).path)
            prefix = f"/dav/spaces/{drive_id}/"
            if not dest_path.startswith(prefix):
                self._send(400, b"Bad Destination", "text/plain")
                return
            dst_rel = dest_path[len(prefix) :].strip("/")
            with st.lock:
                drive_fs = st.fs.get(drive_id, {})
                if src_rel not in drive_fs:
                    self._send(404, b"Not Found", "text/plain")
                    return
                drive_fs[dst_rel] = drive_fs.pop(src_rel)
            self._send(201, b"", "text/plain")

        def do_DELETE(self) -> None:
            st = state_holder[0]
            if not self._check_auth():
                self._send(401, b"Unauthorized", "text/plain")
                return
            path = urllib.parse.urlsplit(self.path).path
            if path.startswith("/graph/v1beta1/drives/") and "/permissions/" in path:
                parts = [urllib.parse.unquote(p) for p in path.split("/")]
                drive_id = parts[4]
                item_id = parts[6]
                perm_id = parts[8]
                perms = st.permissions.get((drive_id, item_id), [])
                st.permissions[(drive_id, item_id)] = [p for p in perms if p["id"] != perm_id]
                self._send(204, b"", "text/plain")
                return

            dav = self._parse_dav_path()
            if dav is None:
                self._send(404, b"Not Found", "text/plain")
                return
            drive_id, rel = dav
            with st.lock:
                drive_fs = st.fs.get(drive_id, {})
                if rel not in drive_fs:
                    self._send(404, b"Not Found", "text/plain")
                    return
                del drive_fs[rel]
            self._send(204, b"", "text/plain")

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    base_url = f"http://127.0.0.1:{port}"
    state_holder.append(MockOpenCloudState(base_url))
    t = threading.Thread(target=server.serve_forever, kwargs={"poll_interval": 0.05}, daemon=True)
    t.start()
    return server, state_holder[0], t


def write_executable(path: Path, content: str) -> Path:
    path.write_text(content, encoding="utf-8")
    path.chmod(0o755)
    return path


class TestWaveF2RemoteOpenCloudSync(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.server, cls.srv_state, cls.srv_thread = start_mock_opencloud_server()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory(prefix="pale-flint-f2-test-")
        self.root = Path(self.tmp.name)
        self.state_dir = self.root / "state"
        self.config_dir = self.root / "config"
        self.cache_dir = self.root / "cache"
        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir(parents=True, exist_ok=True)
        self.secret_db = self.root / "mock-secret-db.json"

        # Build a mock secret-tool shim to exercise the real subprocess path
        self.secret_shim = write_executable(
            self.bin_dir / "secret-tool",
            f"""#!{sys.executable}
import json, os, sys
from pathlib import Path
db_path = Path({str(self.secret_db)!r})
data = json.loads(db_path.read_text("utf-8")) if db_path.is_file() else {{}}
args = sys.argv[1:]
cmd = args[0]
pairs = []
i = 1
while i < len(args):
    if args[i].startswith("--label"):
        if "=" not in args[i]:
            i += 1
        i += 1
        continue
    if i + 1 < len(args):
        pairs.append((args[i], args[i+1]))
        i += 2
    else:
        i += 1
key = "|".join(f"{{k}}={{v}}" for k, v in sorted(pairs))
if cmd == "store":
    data[key] = sys.stdin.read()
    db_path.write_text(json.dumps(data), "utf-8")
    sys.exit(0)
if cmd == "lookup":
    if key in data:
        sys.stdout.write(data[key])
        sys.exit(0)
    sys.exit(1)
if cmd == "clear":
    data.pop(key, None)
    db_path.write_text(json.dumps(data), "utf-8")
    sys.exit(0)
sys.exit(2)
""",
        )

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def base_env(self) -> dict[str, str]:
        env = dict(os.environ)
        env["PALE_FLINT_FILES_STATE_DIR"] = str(self.state_dir)
        env["PALE_FLINT_FILES_CONFIG_DIR"] = str(self.config_dir)
        env["PALE_FLINT_FILES_CACHE_DIR"] = str(self.cache_dir)
        env["PALE_FLINT_FILES_SECRET_CMD"] = str(self.secret_shim)
        env["PALE_FLINT_FILES_ALLOW_INSECURE_HTTP"] = "1"
        return env

    def run_json(self, helper: Path, args: list[str], stdin_text: str | None = None, env_extra: dict[str, str] | None = None) -> tuple[int, dict[str, Any]]:
        env = self.base_env()
        if env_extra:
            env.update(env_extra)
        res = subprocess.run(
            [sys.executable, str(helper), *args],
            input=stdin_text,
            text=True,
            capture_output=True,
            env=env,
            check=False,
        )
        lines = [ln for ln in res.stdout.splitlines() if ln.strip()]
        self.assertTrue(lines, f"No JSON output (rc={res.returncode}, stderr={res.stderr})")
        return res.returncode, json.loads(lines[-1])

    def run_ndjson(self, helper: Path, args: list[str], env_extra: dict[str, str] | None = None) -> tuple[int, list[dict[str, Any]]]:
        env = self.base_env()
        if env_extra:
            env.update(env_extra)
        res = subprocess.run(
            [sys.executable, str(helper), *args],
            text=True,
            capture_output=True,
            env=env,
            check=False,
        )
        events = [json.loads(ln) for ln in res.stdout.splitlines() if ln.strip()]
        return res.returncode, events

    def login_oidc_helper(self, sync_mode: str | None = None) -> tuple[dict[str, Any], dict[str, Any]]:
        env = self.base_env()
        cmd = [sys.executable, str(HELPER_OPENCLOUD), "login", "--server", self.srv_state.base_url, "--no-browser", "--timeout", "15"]
        if sync_mode:
            cmd.extend(["--sync-mode", sync_mode])
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        )
        assert proc.stdout is not None
        first_line = proc.stdout.readline().strip()
        auth_evt = json.loads(first_line)
        self.assertEqual(auth_evt["event"], "auth_url")
        parsed_auth = urllib.parse.urlsplit(auth_evt["url"])
        qs = urllib.parse.parse_qs(parsed_auth.query)
        self.assertEqual(qs["code_challenge_method"][0], "S256")
        self.assertEqual(qs["client_id"][0], "OpenCloudDesktop")
        redirect_uri = qs["redirect_uri"][0]
        self.assertRegex(redirect_uri, r"^http://127\.0\.0\.1:[0-9]+$")
        self.assertEqual(auth_evt["redirectUri"], redirect_uri)
        state_tok = qs["state"][0]
        challenge = qs["code_challenge"][0]

        cb_url = f"{redirect_uri}?code=mock-auth-code&state={urllib.parse.quote(state_tok)}"
        with urllib.request.urlopen(cb_url, timeout=5) as resp:
            self.assertEqual(resp.status, 200)

        rest_out, stderr = proc.communicate(timeout=10)
        self.assertEqual(proc.returncode, 0, f"login failed: {stderr}")
        done_evt = json.loads([ln for ln in rest_out.splitlines() if ln.strip()][-1])
        self.assertTrue(done_evt["ok"])
        self.assertEqual(done_evt["user"], "attodao")

        # Verify PKCE S256 verifier matches challenge
        digest = hashlib.sha256(self.srv_state.last_pkce_verifier.encode("ascii")).digest()
        computed = base64.urlsafe_b64encode(digest).decode("ascii").rstrip("=")
        self.assertEqual(computed, challenge)
        return done_evt, auth_evt

    def test_01_opencloud_discover_oidc_pkce_and_no_plaintext_secrets(self) -> None:
        rc, disc = self.run_json(HELPER_OPENCLOUD, ["discover", "--server", self.srv_state.base_url])
        self.assertEqual(rc, 0)
        self.assertTrue(disc["ok"])
        self.assertEqual(disc["clientId"], "OpenCloudDesktop")
        self.assertTrue(disc["tokenEndpoint"].endswith("/konnect/v1/token"))

        self.login_oidc_helper()

        # Verify zero secrets in files-state.json
        state_text = (self.state_dir / "files-state.json").read_text("utf-8")
        self.assertNotIn("tok-access-", state_text)
        self.assertNotIn("tok-refresh-", state_text)

        # Verify token stored in mock secret-tool DB
        secret_db = json.loads(self.secret_db.read_text("utf-8"))
        self.assertTrue(any("tok-access-" in v for v in secret_db.values()))

    def test_02_opencloud_refresh_token_rotation_and_spaces(self) -> None:
        self.login_oidc_helper()
        # Force token to appear expiring in 10s (< 60s threshold)
        db = json.loads(self.secret_db.read_text("utf-8"))
        for k, v in list(db.items()):
            bundle = json.loads(v)
            old_refresh = bundle["refresh_token"]
            bundle["expires_at"] = int(time.time()) + 10
            db[k] = json.dumps(bundle)
        self.secret_db.write_text(json.dumps(db), "utf-8")

        before_refresh = self.srv_state.refresh_calls
        rc, sp = self.run_json(HELPER_OPENCLOUD, ["spaces"])
        self.assertEqual(rc, 0)
        self.assertTrue(sp["ok"])
        self.assertEqual(self.srv_state.refresh_calls, before_refresh + 1)

        # Verify refresh_token rotated in secret store
        db_after = json.loads(self.secret_db.read_text("utf-8"))
        rotated_bundle = json.loads(next(iter(db_after.values())))
        self.assertNotEqual(rotated_bundle["refresh_token"], old_refresh)

        cats = {d["id"]: d["category"] for d in sp["drives"]}
        self.assertEqual(cats["personal$1"], "personal")
        self.assertEqual(cats["project$eng"], "projects")
        self.assertEqual(cats["shares$jail"], "shared")

    def test_03_opencloud_webdav_crud_and_share_links(self) -> None:
        self.login_oidc_helper()
        self.run_json(HELPER_OPENCLOUD, ["spaces"])

        rc, mk = self.run_json(HELPER_OPENCLOUD, ["mkdir", "--drive-id", "personal$1", "--rel-path", "Work"])
        self.assertEqual(rc, 0)
        self.assertTrue(mk["ok"])

        src_file = self.root / "upload.txt"
        src_file.write_text("hello opencloud\n", encoding="utf-8")
        rc, ul_evts = self.run_ndjson(
            HELPER_OPENCLOUD,
            ["upload", "--drive-id", "personal$1", "--rel-path", "Work/hello.txt", "--src", str(src_file)],
        )
        self.assertEqual(rc, 0)
        self.assertEqual(ul_evts[-1]["event"], "done")
        self.assertTrue(ul_evts[-1]["etag"])

        rc, lst = self.run_json(HELPER_OPENCLOUD, ["list", "--drive-id", "personal$1", "--rel-path", "Work"])
        self.assertEqual(rc, 0)
        names = [e["name"] for e in lst["entries"]]
        self.assertIn("hello.txt", names)

        dl_file = self.root / "downloaded.txt"
        rc, dl_evts = self.run_ndjson(
            HELPER_OPENCLOUD,
            ["download", "--drive-id", "personal$1", "--rel-path", "Work/hello.txt", "--dest", str(dl_file)],
        )
        self.assertEqual(rc, 0)
        self.assertEqual(dl_file.read_text("utf-8"), "hello opencloud\n")

        rc, mv = self.run_json(
            HELPER_OPENCLOUD,
            ["move", "--drive-id", "personal$1", "--src-rel-path", "Work/hello.txt", "--dst-rel-path", "Work/renamed.txt"],
        )
        self.assertEqual(rc, 0)
        self.assertTrue(mv["ok"])

        # Share link: empty password rejected by server
        rc, sh_fail = self.run_json(
            HELPER_OPENCLOUD,
            ["share-create", "--drive-id", "personal$1", "--item-id", "item-plan", "--type", "view"],
        )
        self.assertNotEqual(rc, 0)
        self.assertFalse(sh_fail["ok"])

        # Share link: with password-env succeeds
        rc, sh_ok = self.run_json(
            HELPER_OPENCLOUD,
            ["share-create", "--drive-id", "personal$1", "--item-id", "item-plan", "--type", "view", "--password-env", "TEST_SHARE_PWD", "--expires-days", "7"],
            env_extra={"TEST_SHARE_PWD": "Sup3r!Secret99"},
        )
        self.assertEqual(rc, 0)
        self.assertTrue(sh_ok["ok"])
        self.assertTrue(sh_ok["hasPassword"])
        self.assertIn("/s/", sh_ok["webUrl"])
        perm_id = sh_ok["id"]

        # Share link: auto-generated password
        rc, sh_gen = self.run_json(
            HELPER_OPENCLOUD,
            ["share-create", "--drive-id", "personal$1", "--item-id", "item-plan", "--type", "edit", "--generate-password"],
        )
        self.assertEqual(rc, 0)
        self.assertTrue(len(sh_gen["generatedPassword"]) >= 16)

        rc, sh_list = self.run_json(HELPER_OPENCLOUD, ["share-list", "--drive-id", "personal$1", "--item-id", "item-plan"])
        self.assertEqual(rc, 0)
        self.assertEqual(len(sh_list["permissions"]), 2)

        rc, sh_del = self.run_json(
            HELPER_OPENCLOUD,
            ["share-delete", "--drive-id", "personal$1", "--item-id", "item-plan", "--perm-id", perm_id],
        )
        self.assertEqual(rc, 0)
        self.assertTrue(sh_del["ok"])

        rc, rm = self.run_json(HELPER_OPENCLOUD, ["delete", "--drive-id", "personal$1", "--rel-path", "Work/renamed.txt"])
        self.assertEqual(rc, 0)
        self.assertTrue(rm["ok"])

    def test_04_sync_unconfigured_idle(self) -> None:
        rc, out = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertFalse(out["account"]["configured"])
        sync_state_path = self.state_dir / "files-sync-state.json"
        self.assertTrue(sync_state_path.is_file())
        mode = stat.S_IMODE(sync_state_path.stat().st_mode)
        self.assertEqual(mode, 0o600)

    def test_05_sync_two_way_conflict_preservation_and_safe_unpin(self) -> None:
        self.login_oidc_helper()
        self.srv_state.set_remote_file("personal$1", "Notes/plan.md", b"# Plan v1\n")

        # Pin Notes/plan.md
        rc, pin_res = self.run_json(HELPER_OPENCLOUD, ["pin", "--drive-id", "personal$1", "--rel-path", "Notes/plan.md"])
        self.assertEqual(rc, 0)
        self.assertTrue(pin_res["pinned"])

        # 1. Initial sync downloads file
        rc, st1 = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertTrue(st1["account"]["online"])
        local_plan = self.cache_dir / "personal$1" / "Notes" / "plan.md"
        self.assertEqual(local_plan.read_text("utf-8"), "# Plan v1\n")
        self.assertEqual(st1["pinnedItems"]["personal$1:Notes/plan.md"]["sync"], "synced")

        # 2. Local edit -> uploaded to remote
        time.sleep(0.02)
        local_plan.write_text("# Plan v2 local edit\n", encoding="utf-8")
        rc, st2 = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertEqual(self.srv_state.fs["personal$1"]["Notes/plan.md"]["content"], b"# Plan v2 local edit\n")
        self.assertEqual(st2["pinnedItems"]["personal$1:Notes/plan.md"]["sync"], "synced")

        # 3. Remote edit -> downloaded to local
        self.srv_state.set_remote_file("personal$1", "Notes/plan.md", b"# Plan v3 remote edit\n")
        rc, st3 = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertEqual(local_plan.read_text("utf-8"), "# Plan v3 remote edit\n")
        self.assertEqual(st3["pinnedItems"]["personal$1:Notes/plan.md"]["sync"], "synced")

        # 4. Concurrent local AND remote edit -> CONFLICT COPY PRESERVED, ZERO DATA LOSS!
        time.sleep(0.02)
        local_plan.write_text("# Plan v4 LOCAL concurrent edit\n", encoding="utf-8")
        self.srv_state.set_remote_file("personal$1", "Notes/plan.md", b"# Plan v4 REMOTE concurrent edit\n")
        rc, st4 = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        item_st = st4["pinnedItems"]["personal$1:Notes/plan.md"]
        self.assertEqual(item_st["sync"], "conflict")
        conflict_copy = Path(item_st["conflictCopy"])
        self.assertTrue(conflict_copy.is_file())
        self.assertIn("(conflict ", conflict_copy.name)
        self.assertEqual(conflict_copy.read_text("utf-8"), "# Plan v4 LOCAL concurrent edit\n")
        self.assertEqual(local_plan.read_text("utf-8"), "# Plan v4 REMOTE concurrent edit\n")

        # 5. Safe unpin: dirty local file is NOT deleted; clean file IS evicted
        time.sleep(0.02)
        local_plan.write_text("# Unsynced local edit\n", encoding="utf-8")
        rc, unpin_dirty = self.run_json(HELPER_OPENCLOUD, ["pin", "--drive-id", "personal$1", "--rel-path", "Notes/plan.md", "--unpin"])
        self.assertEqual(rc, 0)
        self.assertFalse(unpin_dirty["evictedLocal"])
        self.assertTrue(local_plan.is_file())

        # Re-pin, sync clean, then unpin -> evicted
        self.run_json(HELPER_OPENCLOUD, ["pin", "--drive-id", "personal$1", "--rel-path", "Notes/plan.md"])
        self.run_json(HELPER_SYNC, ["--once"])
        rc, unpin_clean = self.run_json(HELPER_OPENCLOUD, ["pin", "--drive-id", "personal$1", "--rel-path", "Notes/plan.md", "--unpin"])
        self.assertEqual(rc, 0)
        self.assertTrue(unpin_clean["evictedLocal"])
        self.assertFalse(local_plan.exists())

        # 6. Continuous-sync folder uploads new local file
        files_state_path = self.state_dir / "files-state.json"
        fstate = json.loads(files_state_path.read_text("utf-8"))
        fstate["syncedFolders"] = [{"driveId": "personal$1", "relPath": "SyncFolder"}]
        files_state_path.write_text(json.dumps(fstate), "utf-8")
        new_local = self.cache_dir / "personal$1" / "SyncFolder" / "created_locally.txt"
        new_local.parent.mkdir(parents=True, exist_ok=True)
        new_local.write_text("brand new local file\n", encoding="utf-8")
        rc, st5 = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertEqual(
            self.srv_state.fs["personal$1"]["SyncFolder/created_locally.txt"]["content"],
            b"brand new local file\n",
        )

    def test_06_remote_webdav_and_bookmarks(self) -> None:
        # Bookmark save rejects secret fields
        rc, bad_bm = self.run_json(
            HELPER_REMOTE,
            ["bookmarks-save", "--json", json.dumps({"protocol": "webdav", "uri": f"{self.srv_state.base_url}/dav/spaces/personal$1/", "password": "nope"})],
        )
        self.assertNotEqual(rc, 0)
        self.assertFalse(bad_bm["ok"])

        dav_root = f"{self.srv_state.base_url}/dav/spaces/personal$1"
        rc, bm = self.run_json(
            HELPER_REMOTE,
            ["bookmarks-save", "--json", json.dumps({"id": "dav-test", "name": "Test DAV", "protocol": "webdav", "uri": f"{dav_root}/", "username": "alice"})],
        )
        self.assertEqual(rc, 0)
        acct_key = bm["bookmark"]["accountKey"]

        # Store credential via stdin
        rc, cs = self.run_json(
            HELPER_REMOTE,
            ["credential-store", "--kind", "webdav", "--account", acct_key],
            stdin_text="webdav-secret-pass\n",
        )
        self.assertEqual(rc, 0)

        rc, tst = self.run_json(HELPER_REMOTE, ["test", "--uri", f"{dav_root}/", "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertTrue(tst["ok"])

        rc, lst = self.run_json(HELPER_REMOTE, ["list", "--uri", f"{dav_root}/", "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertTrue(any(e["name"] == "Notes" for e in lst["entries"]))

        local_src = self.root / "dav-up.txt"
        local_src.write_text("webdav payload", encoding="utf-8")
        rc, ul = self.run_ndjson(HELPER_REMOTE, ["upload", "--src", str(local_src), "--uri", f"{dav_root}/dav-up.txt", "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertEqual(ul[-1]["event"], "done")

        local_dl = self.root / "dav-dl.txt"
        rc, dl = self.run_ndjson(HELPER_REMOTE, ["download", "--uri", f"{dav_root}/dav-up.txt", "--dest", str(local_dl), "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertEqual(local_dl.read_text("utf-8"), "webdav payload")

        rc, rn = self.run_json(HELPER_REMOTE, ["rename", "--uri", f"{dav_root}/dav-up.txt", "--name", "dav-renamed.txt", "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertTrue(rn["ok"])

        rc, rm = self.run_json(HELPER_REMOTE, ["delete", "--uri", f"{dav_root}/dav-renamed.txt", "--bookmark-id", "dav-test"])
        self.assertEqual(rc, 0)

        rc, brm = self.run_json(HELPER_REMOTE, ["bookmarks-remove", "--id", "dav-test"])
        self.assertEqual(rc, 0)
        self.assertTrue(brm["removed"])

    def test_07_remote_sftp_and_smb_shims_and_auth_file_cleanup(self) -> None:
        sftp_log = self.root / "sftp.log"
        sftp_shim = write_executable(
            self.bin_dir / "sftp",
            f"""#!{sys.executable}
import os, re, shlex, shutil, sys
from pathlib import Path
batch = sys.stdin.read()
Path({str(sftp_log)!r}).write_text(repr(sys.argv[1:]) + "\\n" + batch, "utf-8")
line = batch.strip().splitlines()[0]
if line.startswith("pwd"):
    print("Remote working directory: /home/user")
elif line.startswith("ls -la"):
    print("sftp> ls -la /data")
    print("drwxr-xr-x    2 alice users        4096 Dec 23 12:00 docs")
    print("-rw-r--r--    1 alice users        2048 Dec 23 12:01 report.pdf")
    print("lrwxrwxrwx    1 alice users          10 Dec 23 12:02 latest -> report.pdf")
elif line.startswith("get "):
    parts = shlex.split(line)
    Path(parts[2]).write_bytes(b"sftp-file-bytes")
elif line.startswith("put "):
    parts = shlex.split(line)
    assert Path(parts[1]).is_file()
sys.exit(0)
""",
        )

        smb_log = self.root / "smb.log"
        smb_auth_path_log = self.root / "smb-auth-path.txt"
        smb_shim = write_executable(
            self.bin_dir / "smbclient",
            f"""#!{sys.executable}
import os, shlex, stat, sys
from pathlib import Path
argv = sys.argv[1:]
Path({str(smb_log)!r}).write_text(repr(argv), "utf-8")
auth_idx = argv.index("-A") + 1
auth_path = Path(argv[auth_idx])
mode = stat.S_IMODE(auth_path.stat().st_mode)
assert mode == 0o600, f"Expected 0600 auth file, got {{oct(mode)}}"
auth_txt = auth_path.read_text("utf-8")
assert "password = MySmb!Pass99" in auth_txt
Path({str(smb_auth_path_log)!r}).write_text(str(auth_path), "utf-8")
cmd = argv[argv.index("-c") + 1]
if cmd == "ls" or cmd.endswith("; ls"):
    print("  .                                   D        0  Wed Dec 23 12:00:00 2026")
    print("  ..                                  D        0  Wed Dec 23 12:00:00 2026")
    print("  Invoices                            D        0  Wed Dec 23 12:05:00 2026")
    print("  budget.xlsx                         A    45120  Wed Dec 23 12:06:00 2026")
elif cmd.startswith("get "):
    parts = shlex.split(cmd)
    Path(parts[2]).write_bytes(b"smb-file-bytes")
elif cmd.startswith("put "):
    parts = shlex.split(cmd)
    assert Path(parts[1]).is_file()
sys.exit(0)
""",
        )

        env_extra = {
            "PALE_FLINT_FILES_SFTP_CMD": str(sftp_shim),
            "PALE_FLINT_FILES_SMBCLIENT_CMD": str(smb_shim),
        }

        # SFTP tests
        rc, st_sftp = self.run_json(HELPER_REMOTE, ["test", "--uri", "sftp://alice@nas.local/data"], env_extra=env_extra)
        self.assertEqual(rc, 0)
        self.assertEqual(st_sftp["protocol"], "sftp")

        rc, ls_sftp = self.run_json(HELPER_REMOTE, ["list", "--uri", "sftp://alice@nas.local/data"], env_extra=env_extra)
        self.assertEqual(rc, 0)
        names = {e["name"]: e for e in ls_sftp["entries"]}
        self.assertEqual(names["docs"]["kind"], "folder")
        self.assertEqual(names["report.pdf"]["sizeBytes"], 2048)
        self.assertTrue(names["latest"]["isSymlink"])
        self.assertEqual(names["latest"]["symlinkTarget"], "report.pdf")

        sftp_dl = self.root / "sftp-out.bin"
        rc, dl_evts = self.run_ndjson(HELPER_REMOTE, ["download", "--uri", "sftp://alice@nas.local/data/report.pdf", "--dest", str(sftp_dl)], env_extra=env_extra)
        self.assertEqual(rc, 0)
        self.assertEqual(sftp_dl.read_bytes(), b"sftp-file-bytes")

        # Control-char injection rejected
        rc, bad_sftp = self.run_json(HELPER_REMOTE, ["list", "--uri", "sftp://alice@nas.local/data\n!id"], env_extra=env_extra)
        self.assertNotEqual(rc, 0)
        self.assertFalse(bad_sftp["ok"])

        # SMB tests
        rc, cs = self.run_json(
            HELPER_REMOTE,
            ["credential-store", "--kind", "smb", "--account", "alice@nas.local"],
            stdin_text="MySmb!Pass99\n",
            env_extra=env_extra,
        )
        self.assertEqual(rc, 0)

        rc, ls_smb = self.run_json(HELPER_REMOTE, ["list", "--uri", "smb://alice@nas.local/share/finance"], env_extra=env_extra)
        self.assertEqual(rc, 0)
        smb_names = {e["name"]: e for e in ls_smb["entries"]}
        self.assertEqual(smb_names["Invoices"]["kind"], "folder")
        self.assertEqual(smb_names["budget.xlsx"]["sizeBytes"], 45120)

        # Verify SMB password NEVER appeared in argv AND temp auth file was unlinked!
        self.assertNotIn("MySmb!Pass99", smb_log.read_text("utf-8"))
        recorded_auth_path = Path(smb_auth_path_log.read_text("utf-8").strip())
        self.assertFalse(recorded_auth_path.exists(), f"Temp SMB auth file was not unlinked: {recorded_auth_path}")

        smb_dl = self.root / "smb-out.bin"
        rc, smb_dl_evts = self.run_ndjson(HELPER_REMOTE, ["download", "--uri", "smb://alice@nas.local/share/budget.xlsx", "--dest", str(smb_dl)], env_extra=env_extra)
        self.assertEqual(rc, 0)
        self.assertEqual(smb_dl.read_bytes(), b"smb-file-bytes")

    def test_08_wave_f5_oidc_client_id_redirect_uri_and_sync_mode(self) -> None:
        # /config.json serves client_id="web", yet discover must preserve OpenCloudDesktop.
        rc, disc = self.run_json(HELPER_OPENCLOUD, ["discover", "--server", self.srv_state.base_url])
        self.assertEqual(rc, 0)
        self.assertTrue(disc["ok"])
        self.assertEqual(disc["clientId"], "OpenCloudDesktop")
        self.assertEqual(disc.get("webClientId"), "web")

        # login must use trailing-slash-free loopback redirect_uri, OpenCloudDesktop client_id, and persist --sync-mode selective.
        done_evt, auth_evt = self.login_oidc_helper(sync_mode="selective")
        self.assertEqual(done_evt["syncMode"], "selective")
        self.assertRegex(auth_evt["redirectUri"], r"^http://127\.0\.0\.1:[0-9]+$")
        self.assertIn("client_id=OpenCloudDesktop", auth_evt["url"])

        state_data = json.loads((self.state_dir / "files-state.json").read_text("utf-8"))
        self.assertEqual(state_data["opencloud"]["syncMode"], "selective")
        self.assertEqual(state_data["opencloud"]["clientId"], "OpenCloudDesktop")

        rc, sync_out = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)
        self.assertEqual(sync_out["account"]["syncMode"], "selective")

    def test_09_wave_f5_drive_alias_resolution_and_offline_list(self) -> None:
        self.login_oidc_helper()

        # Alias "personal" resolves to "personal$1" even before explicit `spaces` call
        rc, lst_personal = self.run_json(HELPER_OPENCLOUD, ["list", "--drive-id", "personal"])
        self.assertEqual(rc, 0)
        self.assertTrue(lst_personal["ok"])
        self.assertEqual(lst_personal["driveId"], "personal$1")
        self.assertTrue(any(e["name"] == "Notes" for e in lst_personal["entries"]))

        # Alias "projects" resolves to "project$eng"
        rc, lst_projects = self.run_json(HELPER_OPENCLOUD, ["list", "--drive-id", "projects"])
        self.assertEqual(rc, 0)
        self.assertTrue(lst_projects["ok"])
        self.assertEqual(lst_projects["driveId"], "project$eng")
        self.assertTrue(any(e["name"] == "spec.txt" for e in lst_projects["entries"]))

        # Pin via alias "personal" resolves to canonical drive ID "personal$1"
        rc, pin_res = self.run_json(HELPER_OPENCLOUD, ["pin", "--drive-id", "personal", "--rel-path", "Notes/plan.md"])
        self.assertEqual(rc, 0)
        self.assertEqual(pin_res["driveId"], "personal$1")
        self.assertEqual(pin_res["key"], "personal$1:Notes/plan.md")

        # Sync once so local cache & files-sync-state.json are populated
        rc, _sync_st = self.run_json(HELPER_SYNC, ["--once"])
        self.assertEqual(rc, 0)

        # Point serverUrl to an unreachable port so any network call would fail
        state_path = self.state_dir / "files-state.json"
        st_data = json.loads(state_path.read_text("utf-8"))
        st_data["opencloud"]["serverUrl"] = "http://127.0.0.1:1"
        state_path.write_text(json.dumps(st_data), "utf-8")

        # `list --drive-id offline` must succeed with ZERO network requests and return pinned entries
        rc, lst_offline = self.run_json(HELPER_OPENCLOUD, ["list", "--drive-id", "offline"])
        self.assertEqual(rc, 0)
        self.assertTrue(lst_offline["ok"])
        self.assertEqual(lst_offline["driveId"], "offline")
        self.assertEqual(len(lst_offline["entries"]), 1)
        self.assertEqual(lst_offline["entries"][0]["name"], "plan.md")
        self.assertEqual(lst_offline["entries"][0]["driveId"], "personal$1")
        self.assertTrue(lst_offline["entries"][0]["pinned"])

    def test_10_wave_f5_remote_credential_store_secret_env_and_bookmark_account(self) -> None:
        dav_root = f"{self.srv_state.base_url}/dav/spaces/personal$1"
        acct_key = "alice@127.0.0.1"

        rc, cs = self.run_json(
            HELPER_REMOTE,
            ["credential-store", "--kind", "webdav", "--account", acct_key, "--secret-env", "PALE_FLINT_REMOTE_SECRET"],
            env_extra={"PALE_FLINT_REMOTE_SECRET": "env-secret-pw-42"},
        )
        self.assertEqual(rc, 0)
        self.assertTrue(cs["ok"])
        self.assertEqual(cs["account"], acct_key)

        # Verify secret stored in mock secret-tool DB
        secret_db = json.loads(self.secret_db.read_text("utf-8"))
        self.assertTrue(any(v == "env-secret-pw-42" for v in secret_db.values()))

        # Save bookmark with `account` field and verify URI-based list without --bookmark-id resolves it
        rc, bm = self.run_json(
            HELPER_REMOTE,
            [
                "bookmarks-save",
                "--json",
                json.dumps(
                    {
                        "id": "dav-env-test",
                        "name": "Env DAV",
                        "protocol": "webdav",
                        "uri": f"{dav_root}/",
                        "username": "alice",
                        "account": acct_key,
                    }
                ),
            ],
        )
        self.assertEqual(rc, 0)
        self.assertEqual(bm["bookmark"]["account"], acct_key)
        self.assertEqual(bm["bookmark"]["accountKey"], acct_key)

        rc, lst = self.run_json(HELPER_REMOTE, ["list", "--uri", f"{dav_root}/"])
        self.assertEqual(rc, 0)
        self.assertTrue(lst["ok"])
        self.assertTrue(any(e["name"] == "Notes" for e in lst["entries"]))


if __name__ == "__main__":
    unittest.main()
