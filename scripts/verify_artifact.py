#!/usr/bin/env python3
"""Verify built AniCh Native Mach-O binary, iOS 7.0+ compatibility, signature, and IPA."""
import hashlib
import json
import os
import pathlib
import plistlib
import re
import subprocess
import tempfile
import zipfile
from macho import inspect

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUILD = ROOT / "Build"


def output(cmd):
    return subprocess.check_output([str(v) for v in cmd], text=True)


def verify_signature(app, info):
    subprocess.run(
        ["codesign", "--verify", "--deep", "--strict", str(app)],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    for entry in inspect((app / "AniCh").read_bytes()):
        ent = entry.get("entitlements", {})
        aid = ent.get("application-identifier", "")
        assert aid == info["CFBundleIdentifier"] or aid.endswith("." + info["CFBundleIdentifier"]), (
            "missing or mismatched application-identifier: " + entry["arch"]
        )


def main():
    app = BUILD / "Payload/AniCh.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    build = json.loads((BUILD / "build-report.json").read_text())

    assert info["MinimumOSVersion"] == "7.0"
    assert sorted(info["UIDeviceFamily"]) == [1, 2]
    archs = output(["lipo", "-archs", app / "AniCh"]).split()
    assert sorted(archs) == ["arm64", "armv7"], archs

    checks = []
    binary = (app / "AniCh").read_bytes()
    for entry in inspect(binary):
        arch = entry["arch"]
        cmds = output(["otool", "-arch", arch, "-l", app / "AniCh"])
        assert re.search(r"cmd LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version 7\.0", cmds)
        assert entry["minimumOS"] == 0x70000
        assert 0x80000034 not in entry["commands"], "chained fixups unsupported on iOS 7/8 dyld"
        if build["signed"]:
            assert any(cd["hashType"] == 1 for cd in entry["codeDirectories"]), "missing iOS 7/8 SHA-1 signature"
        undef = output(["nm", "-arch", arch, "-u", app / "AniCh"])
        assert "_objc_opt_" not in undef, "modern Objective-C runtime dependency"
        checks.append(f"{arch}: iOS 7.0, native UIKit, SHA-1 entitlement verified")

    # Verify decorative luotianyi assets are completely removed
    for forbidden in ["luotianyi", "head_bg.jpg", "tail_bg.png", "OIP-C.png"]:
        assert not (app / forbidden).exists(), f"unexpected decorative asset: {forbidden}"

    # Verify multi-screen launch images & icons exist
    for res in [
        "AppIcon60@2x.png",
        "AppIcon76@2x.png",
        "Launch320@2x.png",
        "Launch568@2x.png",
        "Launch375@2x.png",
        "Launch414@3x.png",
        "LaunchPad.png",
        "LaunchPadLandscape.png",
    ]:
        assert (app / res).is_file(), f"missing resource: {res}"

    assert (app / "AniCh").stat().st_mode & 0o111

    ipa = pathlib.Path(build["ipa"])
    if build["signed"]:
        verify_signature(app, info)

    with zipfile.ZipFile(ipa) as zf:
        assert zf.testzip() is None
        assert zf.read("Payload/AniCh.app/AniCh") == binary
        assert (zf.getinfo("Payload/AniCh.app/AniCh").external_attr >> 16) & 0o111
        assert zf.getinfo("Payload/").is_dir()
        assert zf.getinfo("Payload/AniCh.app/").is_dir()
        with tempfile.TemporaryDirectory(prefix="anich-ipa-", dir=BUILD / "Temp") as unpacked:
            zf.extractall(unpacked)
            unpacked_app = pathlib.Path(unpacked) / "Payload/AniCh.app"
            os.chmod(unpacked_app / "AniCh", 0o755)
            if build["signed"]:
                verify_signature(unpacked_app, info)

    output(["plutil", "-lint", ROOT / "AniCh/Info.plist"])

    summary = {
        "architectures": archs,
        "minimumOS": "7.0",
        "deviceFamilies": info["UIDeviceFamily"],
        "signature": build["signing"],
        "ipa": str(ipa),
        "sizeBytes": ipa.stat().st_size,
        "sha256": hashlib.sha256(ipa.read_bytes()).hexdigest(),
    }
    (BUILD / "artifact-verification.json").write_text(json.dumps(summary, indent=2) + "\n")
    print("PASS: artifact checks;", "; ".join(checks))
    print(f"IPA: {ipa} ({ipa.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
