#!/usr/bin/env python3
"""Compile and run macOS unit tests for AniCh Native core codec."""
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "Build/Tests"
OUT.mkdir(parents=True, exist_ok=True)
BIN = OUT / "test_core"

cmd = [
    "clang",
    "-fobjc-arc",
    "-Wall",
    "-Wextra",
    "-Wno-unused-parameter",
    "-I", str(ROOT / "AniCh/Core"),
    str(ROOT / "AniCh/Core/ACProtobuf.m"),
    str(ROOT / "AniCh/Core/ACLocalStore.m"),
    str(ROOT / "tests/test_core.m"),
    "-framework", "Foundation",
    "-o", str(BIN),
]
subprocess.run(cmd, check=True)
subprocess.run([str(BIN)], check=True)
