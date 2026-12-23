#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Deterministic QML layout breakage auditor for pale-flint debug layout dumps."""

from __future__ import annotations

import argparse
import glob
import json
import os
import sys
from typing import Any


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Audit pale-flint debug layout JSON dumps.")
    p.add_argument("inputs", nargs="+", help="Layout JSON files or directories containing *.layout.json")
    p.add_argument("--out", default="", help="Write machine-readable JSON report to this path")
    p.add_argument(
        "--report-only",
        action="store_true",
        help="Always exit 0 even when layout defects are detected (still records all findings)",
    )
    return p.parse_args()


def collect_files(inputs: list[str]) -> list[str]:
    files: list[str] = []
    for path in inputs:
        if os.path.isdir(path):
            files.extend(sorted(glob.glob(os.path.join(path, "*.layout.json"))))
        elif os.path.isfile(path):
            files.append(path)
    return files


def audit_file(path: str) -> dict[str, Any]:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)

    name = os.path.basename(path)
    monitors = data.get("monitors") or []
    surfaces = data.get("surfaces") or []
    items = data.get("items") or []

    monitor_map: dict[str, tuple[float, float]] = {}
    default_w = 0.0
    default_h = 0.0
    for m in monitors:
        mw = float(m.get("width") or 0)
        mh = float(m.get("height") or 0)
        mname = str(m.get("name") or "")
        if mname:
            monitor_map[mname] = (mw, mh)
        if default_w <= 0 and mw > 0:
            default_w, default_h = mw, mh

    surface_bounds: dict[str, tuple[float, float]] = {}
    findings: list[dict[str, Any]] = []

    for s in surfaces:
        sname = str(s.get("name") or "")
        sw = float(s.get("width") or 0)
        sh = float(s.get("height") or 0)
        vis = bool(s.get("visible"))
        should_vis = bool(s.get("shouldBeVisible"))
        op = float(s.get("opacity") if s.get("opacity") is not None else 1.0)
        screen = str(s.get("screen") or "")
        mw, mh = monitor_map.get(screen, (default_w, default_h))
        bound_w = sw if sw > 0 else mw
        bound_h = sh if sh > 0 else mh
        surface_bounds[sname] = (bound_w, bound_h)

        if should_vis and (not vis or op <= 0.01):
            findings.append(
                {
                    "kind": "stuck_zero_opacity",
                    "surface": sname,
                    "detail": f"surface shouldBeVisible=true but visible={vis} opacity={op}",
                }
            )

    by_id: dict[int, dict[str, Any]] = {}
    for it in items:
        iid = it.get("id")
        if isinstance(iid, int):
            by_id[iid] = it

    def has_clipped_ancestor(it: dict[str, Any]) -> bool:
        if it.get("clipped"):
            return True
        pid = it.get("parentId", -1)
        seen: set[int] = set()
        while isinstance(pid, int) and pid >= 0 and pid not in seen:
            seen.add(pid)
            parent = by_id.get(pid)
            if not parent:
                break
            if parent.get("clip") or parent.get("clipped"):
                return True
            pid = parent.get("parentId", -1)
        return False

    interactive_groups: dict[tuple[str, int], list[dict[str, Any]]] = {}

    for it in items:
        if not it.get("visible"):
            continue
        op = float(it.get("opacity") if it.get("opacity") is not None else 1.0)
        if op <= 0.01:
            continue

        sname = str(it.get("surface") or "")
        tname = str(it.get("type") or "")
        oname = str(it.get("objectName") or "")
        x = float(it.get("x") or 0)
        y = float(it.get("y") or 0)
        w = float(it.get("width") or 0)
        h = float(it.get("height") or 0)
        interactive = bool(it.get("interactive"))
        drag_only = bool(it.get("dragOnly"))
        truncated = bool(it.get("truncated"))
        text_preview = str(it.get("text") or "")

        # 1. Zero-size visible interactive controls
        if interactive and (w <= 0 or h <= 0):
            findings.append(
                {
                    "kind": "zero_size_interactive",
                    "surface": sname,
                    "type": tname,
                    "objectName": oname,
                    "width": w,
                    "height": h,
                    "text": text_preview,
                }
            )
            continue

        # 2. Unexpected Text.truncated == true
        if truncated and text_preview and w > 0 and h > 0:
            findings.append(
                {
                    "kind": "truncated_text",
                    "surface": sname,
                    "type": tname,
                    "objectName": oname,
                    "x": x,
                    "y": y,
                    "width": w,
                    "height": h,
                    "implicitWidth": float(it.get("implicitWidth") or 0),
                    "fontPixelSize": int(it.get("fontPixelSize") or 0),
                    "text": text_preview,
                }
            )

        # 3. Viewport / surface bounds overflow (skip clipped scroll content)
        bw, bh = surface_bounds.get(sname, (default_w, default_h))
        if bw > 0 and bh > 0 and w > 0 and h > 0 and not has_clipped_ancestor(it):
            if x < -1.0 or y < -1.0 or (x + w) > (bw + 1.0) or (y + h) > (bh + 1.0):
                findings.append(
                    {
                        "kind": "viewport_overflow",
                        "surface": sname,
                        "type": tname,
                        "objectName": oname,
                        "rect": [x, y, w, h],
                        "bounds": [bw, bh],
                        "text": text_preview,
                    }
                )

        # Collect interactive controls for sibling overlap audit
        if interactive and not drag_only and w > 0 and h > 0:
            # Skip full-surface backdrop click catchers (>= 90% of surface area)
            if bw > 0 and bh > 0 and (w * h) >= 0.90 * (bw * bh):
                continue
            pid = int(it.get("parentId") if isinstance(it.get("parentId"), int) else -1)
            interactive_groups.setdefault((sname, pid), []).append(it)

    # 4. Unintended sibling overlap among visible interactive controls
    for (sname, _pid), group in interactive_groups.items():
        n = len(group)
        if n < 2:
            continue
        for i in range(n):
            a = group[i]
            ax1, ay1 = float(a.get("x") or 0), float(a.get("y") or 0)
            ax2, ay2 = ax1 + float(a.get("width") or 0), ay1 + float(a.get("height") or 0)
            for j in range(i + 1, n):
                b = group[j]
                bx1, by1 = float(b.get("x") or 0), float(b.get("y") or 0)
                bx2, by2 = bx1 + float(b.get("width") or 0), by1 + float(b.get("height") or 0)
                ox = min(ax2, bx2) - max(ax1, bx1)
                oy = min(ay2, by2) - max(ay1, by1)
                if ox >= 2.0 and oy >= 2.0 and (ox * oy) > 4.0:
                    findings.append(
                        {
                            "kind": "sibling_overlap",
                            "surface": sname,
                            "a": {
                                "type": a.get("type", ""),
                                "objectName": a.get("objectName", ""),
                                "rect": [ax1, ay1, ax2 - ax1, ay2 - ay1],
                            },
                            "b": {
                                "type": b.get("type", ""),
                                "objectName": b.get("objectName", ""),
                                "rect": [bx1, by1, bx2 - bx1, by2 - by1],
                            },
                            "overlapArea": round(ox * oy, 1),
                        }
                    )

    # 5. StatusBar slot row clipping audit: left/right slot rows must fit inside their
    # side-zone containers without horizontal clipping.
    by_surface_name: dict[tuple[str, str], dict[str, Any]] = {}
    for it in items:
        if not it.get("visible"):
            continue
        oname = str(it.get("objectName") or "")
        if oname:
            by_surface_name[(str(it.get("surface") or ""), oname)] = it

    surfaces_seen = sorted({str(it.get("surface") or "") for it in items if it.get("visible")})
    for sname in surfaces_seen:
        for container_name, row_name in (
            ("statusBarLeftSlotContainer", "statusBarLeftSlotRow"),
            ("statusBarRightSlotContainer", "statusBarRightSlotRow"),
        ):
            container = by_surface_name.get((sname, container_name))
            row = by_surface_name.get((sname, row_name))
            if not container or not row:
                continue
            cw = float(container.get("width") or 0)
            rw = float(row.get("implicitWidth") or row.get("width") or 0)
            if rw > cw + 1.0:
                findings.append(
                    {
                        "kind": "bar_slot_clipped",
                        "surface": sname,
                        "container": container_name,
                        "row": row_name,
                        "containerWidth": cw,
                        "rowImplicitWidth": rw,
                        "overflowPx": round(rw - cw, 1),
                    }
                )

    counts: dict[str, int] = {}
    for f in findings:
        k = f["kind"]
        counts[k] = counts.get(k, 0) + 1

    return {
        "file": name,
        "profile": data.get("profile", ""),
        "theme": data.get("theme", ""),
        "surfaceCount": len(surfaces),
        "itemCount": len(items),
        "findingCount": len(findings),
        "countsByKind": counts,
        "findings": findings,
    }


def main() -> int:
    args = parse_args()
    files = collect_files(args.inputs)
    if not files:
        print("check-layout.py: no layout JSON files found", file=sys.stderr)
        return 2

    reports = [audit_file(p) for p in files]
    total_findings = sum(r["findingCount"] for r in reports)
    totals_by_kind: dict[str, int] = {}
    for r in reports:
        for k, v in r["countsByKind"].items():
            totals_by_kind[k] = totals_by_kind.get(k, 0) + v

    summary = {
        "ok": total_findings == 0,
        "reportOnly": bool(args.report_only),
        "filesChecked": len(reports),
        "totalFindings": total_findings,
        "countsByKind": totals_by_kind,
        "files": reports,
    }

    if args.out:
        out_dir = os.path.dirname(os.path.abspath(args.out))
        os.makedirs(out_dir, exist_ok=True)
        with open(args.out, "w", encoding="utf-8") as fh:
            json.dump(summary, fh, indent=2)

    print(
        f"check-layout: checked {len(reports)} layout files, "
        f"totalFindings={total_findings}, byKind={json.dumps(totals_by_kind)}"
    )
    if total_findings > 0 and not args.report_only:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
