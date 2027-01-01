#!/usr/bin/env python3
"""Living Realms v15.2.0 local headless verification pipeline.

Runs sequentially from the jungle-bonfire project root:
  1. godot --headless --path . --import
  2. godot --headless --path . --quit-after 1 --check-only  (0 parse/script error lines)
  3. godot --headless --path . --script res://tools/smoke_test.gd (exit 0 + 0 error lines)
  4. python tools/audit_project.py (exit 0)
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import List, Tuple

ROOT = Path(__file__).resolve().parent.parent
_LOCAL_GODOT_FALLBACK = Path(r"C:\Users\Neian\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe")


def _resolve_godot_bin() -> Path:
    env_bin = os.environ.get("GODOT_BIN", "").strip()
    if env_bin:
        return Path(env_bin)
    which_bin = shutil.which("godot") or shutil.which("godot4")
    if which_bin:
        return Path(which_bin)
    return _LOCAL_GODOT_FALLBACK


GODOT_BIN = _resolve_godot_bin()
ERR_PATTERN = re.compile(r"SCRIPT ERROR:|Parse Error:|Failed to load script|custom_samplers|SHADER ERROR|Shader compilation failed")
WARN_PATTERN = re.compile(r"WARNING:|leaked|ObjectDB instances|resources still in use")


def run_step(label: str, cmd: List[str], scan_errors: bool, timeout_sec: int = 240) -> Tuple[bool, str]:
    print(f"\n=== [{label}] ===")
    print("CMD:", " ".join(cmd))
    t0 = time.monotonic()
    lines: List[str] = []
    try:
        proc = subprocess.Popen(
            cmd,
            cwd=str(ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        assert proc.stdout is not None
        for line in proc.stdout:
            sys.stdout.write(line)
            sys.stdout.flush()
            lines.append(line)
        try:
            rc = proc.wait(timeout=timeout_sec)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            elapsed = time.monotonic() - t0
            return False, f"TIMEOUT after {elapsed:.1f}s"
    except FileNotFoundError as exc:
        return False, f"Executable not found: {exc}"
    except Exception as exc:
        return False, f"Exception: {exc}"

    elapsed = time.monotonic() - t0
    output = "".join(lines)
    err_hits = [ln.strip() for ln in lines if ERR_PATTERN.search(ln)]
    warn_hits = [ln.strip() for ln in lines if WARN_PATTERN.search(ln)]

    if rc != 0:
        return False, f"EXIT {rc} ({elapsed:.1f}s)"
    if scan_errors and err_hits:
        return False, f"{len(err_hits)} script/parse/shader error line(s) ({elapsed:.1f}s): {err_hits[0]}"
    if warn_hits:
        return True, f"PASS ({elapsed:.1f}s, {len(warn_hits)} warning/leak line(s))"
    return True, f"PASS ({elapsed:.1f}s)"


def main() -> int:
    if not GODOT_BIN.is_file():
        print(f"ERROR: Godot console binary not found at: {GODOT_BIN}")
        return 1

    steps = [
        ("1. Godot Import", [str(GODOT_BIN), "--headless", "--path", ".", "--import"], False, 300),
        ("2. Godot Check-Only", [str(GODOT_BIN), "--headless", "--path", ".", "--quit-after", "1", "--check-only"], True, 180),
        ("3. Headless Smoke Test", [str(GODOT_BIN), "--headless", "--path", ".", "--script", "res://tools/smoke_test.gd"], True, 180),
        ("4. Static Project Audit", [sys.executable, "tools/audit_project.py"], False, 120),
    ]

    results: List[Tuple[str, bool, str]] = []
    overall_ok = True
    for label, cmd, scan_err, timeout_sec in steps:
        ok, detail = run_step(label, cmd, scan_errors=scan_err, timeout_sec=timeout_sec)
        results.append((label, ok, detail))
        if not ok:
            overall_ok = False
            print(f"\nSTEP FAILED -> {label}: {detail}")
            break

    print("\n=== VERIFICATION SUMMARY ===")
    for label, ok, detail in results:
        status = "PASS" if ok else "FAIL"
        print(f"  [{status}] {label}: {detail}")
    if len(results) < len(steps):
        for label, _cmd, _scan, _to in steps[len(results):]:
            print(f"  [SKIP] {label}: skipped due to prior failure")

    return 0 if overall_ok else 1


if __name__ == "__main__":
    sys.exit(main())
