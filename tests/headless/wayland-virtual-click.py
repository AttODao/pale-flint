#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Minimal pure-Python Wayland zwlr_virtual_pointer_v1 click helper.

Keeps the virtual pointer device alive long enough for headless compositors
(without physical libinput pointers) to advertise WL_SEAT_CAPABILITY_POINTER
and for Qt6/Wayland clients to bind wl_pointer before delivering motion + click.
Strictly scoped to $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY; never touches /dev/uinput.

Usage: wayland-virtual-click.py <x> <y> <extent_w> <extent_h>
"""

from __future__ import annotations

import os
import select
import socket
import struct
import sys
import time

BTN_LEFT = 0x110  # 272


def pack_string(s: str) -> bytes:
    raw = s.encode("utf-8") + b"\x00"
    pad = (-len(raw)) % 4
    return struct.pack("<I", len(raw)) + raw + (b"\x00" * pad)


def pack_msg(obj_id: int, opcode: int, payload: bytes = b"") -> bytes:
    size = 8 + len(payload)
    return struct.pack("<II", obj_id, (size << 16) | opcode) + payload


class WaylandClient:
    def __init__(self, sock_path: str) -> None:
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(sock_path)
        self.buf = bytearray()
        self.next_id = 2
        self.globals: dict[str, tuple[int, int]] = {}

    def alloc_id(self) -> int:
        oid = self.next_id
        self.next_id += 1
        return oid

    def send(self, obj_id: int, opcode: int, payload: bytes = b"") -> None:
        self.sock.sendall(pack_msg(obj_id, opcode, payload))

    def pump(self, timeout: float = 0.05) -> list[tuple[int, int, bytes]]:
        events: list[tuple[int, int, bytes]] = []
        r, _, _ = select.select([self.sock], [], [], timeout)
        if r:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("Wayland compositor closed connection")
            self.buf.extend(chunk)
        while len(self.buf) >= 8:
            obj_id, size_op = struct.unpack_from("<II", self.buf, 0)
            size = size_op >> 16
            opcode = size_op & 0xFFFF
            if size < 8 or len(self.buf) < size:
                break
            payload = bytes(self.buf[8:size])
            del self.buf[:size]
            if obj_id == 1 and opcode == 0:
                err_obj, err_code, str_len = struct.unpack_from("<III", payload, 0)
                msg = payload[12 : 12 + max(0, str_len - 1)].decode("utf-8", "replace")
                raise RuntimeError(f"wl_display.error(obj={err_obj}, code={err_code}): {msg}")
            events.append((obj_id, opcode, payload))
        return events

    def roundtrip(self, registry_id: int | None = None, deadline: float = 3.0) -> None:
        cb_id = self.alloc_id()
        self.send(1, 0, struct.pack("<I", cb_id))  # wl_display.sync
        end = time.monotonic() + deadline
        while time.monotonic() < end:
            for obj_id, opcode, payload in self.pump(0.05):
                if registry_id is not None and obj_id == registry_id and opcode == 0:
                    name, slen = struct.unpack_from("<II", payload, 0)
                    iface = payload[8 : 8 + max(0, slen - 1)].decode("utf-8", "replace")
                    off = 8 + ((slen + 3) & ~3)
                    version = struct.unpack_from("<I", payload, off)[0]
                    self.globals[iface] = (name, version)
                elif obj_id == cb_id and opcode == 0:
                    return
        raise TimeoutError("Wayland roundtrip timed out")

    def close(self) -> None:
        self.sock.close()


def now_ms() -> int:
    return int(time.monotonic() * 1000) & 0xFFFFFFFF


def main() -> int:
    if len(sys.argv) != 5:
        print(f"Usage: {sys.argv[0]} <x> <y> <extent_w> <extent_h>", file=sys.stderr)
        return 2

    x = max(0, int(round(float(sys.argv[1]))))
    y = max(0, int(round(float(sys.argv[2]))))
    ext_w = max(1, int(round(float(sys.argv[3]))))
    ext_h = max(1, int(round(float(sys.argv[4]))))

    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    wl_display = os.environ.get("WAYLAND_DISPLAY", "")
    if not runtime_dir or not wl_display:
        print("wayland-virtual-click.py: XDG_RUNTIME_DIR and WAYLAND_DISPLAY must be set", file=sys.stderr)
        return 2
    sock_path = wl_display if os.path.isabs(wl_display) else os.path.join(runtime_dir, wl_display)

    client = WaylandClient(sock_path)
    try:
        reg_id = client.alloc_id()
        client.send(1, 1, struct.pack("<I", reg_id))  # wl_display.get_registry
        client.roundtrip(registry_id=reg_id)

        iface = "zwlr_virtual_pointer_manager_v1"
        if iface not in client.globals:
            print(f"wayland-virtual-click.py: compositor missing {iface}", file=sys.stderr)
            return 1

        mgr_name, mgr_ver = client.globals[iface]
        mgr_id = client.alloc_id()
        bind_ver = min(mgr_ver, 2)
        client.send(reg_id, 0, struct.pack("<I", mgr_name) + pack_string(iface) + struct.pack("<II", bind_ver, mgr_id))

        vp_id = client.alloc_id()
        # create_virtual_pointer(seat=0 (null), new_id=vp_id)
        client.send(mgr_id, 0, struct.pack("<II", 0, vp_id))
        client.roundtrip()

        # Wait so compositor broadcasts wl_seat.capabilities(POINTER) and clients bind wl_pointer
        time.sleep(0.25)

        # Move to target absolute position and flush frame
        client.send(vp_id, 1, struct.pack("<IIIII", now_ms(), x, y, ext_w, ext_h))  # motion_absolute
        client.send(vp_id, 4)  # frame
        client.roundtrip()
        time.sleep(0.10)

        # Left mouse button press
        client.send(vp_id, 2, struct.pack("<III", now_ms(), BTN_LEFT, 1))  # button pressed
        client.send(vp_id, 4)  # frame
        client.roundtrip()
        time.sleep(0.06)

        # Left mouse button release
        client.send(vp_id, 2, struct.pack("<III", now_ms(), BTN_LEFT, 0))  # button released
        client.send(vp_id, 4)  # frame
        client.roundtrip()
        time.sleep(0.10)

        # Clean teardown
        client.send(vp_id, 8)  # zwlr_virtual_pointer_v1.destroy
        client.send(mgr_id, 1)  # zwlr_virtual_pointer_manager_v1.destroy
        client.roundtrip()
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
