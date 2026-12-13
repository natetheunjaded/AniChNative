#!/usr/bin/env python3
"""Build universal armv7 + arm64 iOS 7.0+ AniCh Native IPA using CLT and LightNovelLab SDK."""
import argparse
import concurrent.futures
import datetime
import json
import os
import pathlib
import plistlib
import shutil
import subprocess
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEFAULT_SDK = "/Volumes/data/LightNovelLab/Toolchains/iPhoneOS10.3-compat.sdk"


def package(app: pathlib.Path, ipa: pathlib.Path, output: pathlib.Path) -> None:
    with zipfile.ZipFile(ipa, "w", zipfile.ZIP_DEFLATED) as archive:
        for folder in [app.parent, app] + sorted(p for p in app.rglob("*") if p.is_dir()):
            entry = zipfile.ZipInfo(folder.relative_to(output).as_posix() + "/")
            entry.create_system = 3
            entry.external_attr = (0o40755 << 16) | 0x10
            archive.writestr(entry, b"")
        for path in sorted(app.rglob("*")):
            if path.is_file():
                archive.write(path, path.relative_to(output).as_posix())


def run(command, env):
    result = subprocess.run(
        [str(c) for c in command],
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    if result.stdout:
        print(result.stdout, end="")
    if result.returncode:
        raise RuntimeError("Command failed: " + " ".join(str(c) for c in command))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sdk", default=DEFAULT_SDK)
    parser.add_argument("--arch", choices=["armv7", "arm64", "universal"], default="universal")
    parser.add_argument("--identity", help="Development signing identity; omit for AppSync package")
    parser.add_argument("--profile", help="Provisioning profile path, when signing for a stock device")
    parser.add_argument("--signing", choices=["appsync", "unsigned"], default="appsync")
    args = parser.parse_args()

    if bool(args.identity) != bool(args.profile):
        parser.error("--identity and --profile must be supplied together")

    sdk = pathlib.Path(args.sdk)
    if not (sdk / "System/Library/Frameworks/UIKit.framework").exists():
        parser.error("iOS SDK not found: " + str(sdk))

    output = ROOT / "Build"
    temp = output / "Temp"
    cache = output / "Cache/Clang"
    for folder in [output, temp, cache]:
        folder.mkdir(parents=True, exist_ok=True)

    env = dict(os.environ, TMPDIR=str(temp), CLANG_MODULE_CACHE_PATH=str(cache))

    app = output / "Payload/AniCh.app"
    if app.exists():
        shutil.rmtree(app)
    app.mkdir(parents=True, exist_ok=True)

    includes = [ROOT / "AniCh/Core", ROOT / "AniCh/UI", ROOT / "AniCh/App"]
    flags = [
        "-isysroot", sdk,
        "-fobjc-arc",
        "-fblocks",
        "-std=gnu11",
        "-Os",
        "-Wall",
        "-Wextra",
        "-Wno-unused-parameter",
        "-Werror=return-type",
        "-Werror=implicit-function-declaration",
        "-Werror=objc-method-access",
    ]
    for inc in includes:
        flags += ["-I", inc]

    sources = sorted((ROOT / "AniCh").rglob("*.m"))
    binaries = []
    archs = ["armv7", "arm64"] if args.arch == "universal" else [args.arch]

    for arch in archs:
        objects = output / "Objects" / arch
        if objects.exists():
            shutil.rmtree(objects)
        objects.mkdir(parents=True, exist_ok=True)
        commands = []
        for src in sources:
            obj = objects / (src.stem + ".o")
            commands.append(["clang", "-target", arch + "-apple-ios7.0", *flags, "-c", src, "-o", obj])

        print(f"Compiling {arch} ({len(sources)} files)...")
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            futures = [ex.submit(run, cmd, env) for cmd in commands]
            for f in futures:
                f.result()

        binary = output / f"AniCh-{arch}"
        link = [
            "clang",
            "-target", arch + "-apple-ios7.0",
            "-isysroot", sdk,
            "-Wl,-no_adhoc_codesign",
            "-Wl,-no_fixup_chains",
            *sorted(objects.glob("*.o")),
            "-o", binary,
            "-lobjc",
        ]
        for fw in [
            "UIKit",
            "Foundation",
            "CFNetwork",
            "CoreGraphics",
            "QuartzCore",
            "CoreFoundation",
            "AVFoundation",
            "CoreMedia",
            "MediaPlayer",
        ]:
            link += ["-framework", fw]
        run(link, env)
        binaries.append(binary)

    run(["lipo", "-create", *binaries, "-output", app / "AniCh"], env)
    (app / "AniCh").chmod(0o755)

    with (ROOT / "AniCh/Info.plist").open("rb") as f:
        info = plistlib.load(f)
    info["DTPlatformName"] = "iphoneos"
    info["CFBundleSupportedPlatforms"] = ["iPhoneOS"]
    info["DTSDKName"] = "iphoneos10.3"
    info["DTPlatformVersion"] = "10.3"
    (app / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
    (app / "PkgInfo").write_bytes(b"APPL????")

    for res in (ROOT / "AniCh/Resources").rglob("*"):
        if res.is_file():
            shutil.copy2(res, app / res.name)

    if args.profile:
        shutil.copy2(args.profile, app / "embedded.mobileprovision")

    if args.identity:
        profile_data = subprocess.check_output(["security", "cms", "-D", "-i", args.profile], env=env)
        profile = plistlib.loads(profile_data)
        entitlements = profile.get("Entitlements", {})
        app_id = entitlements.get("application-identifier", "")
        if not app_id.endswith("." + info["CFBundleIdentifier"]) and not app_id.endswith(".*"):
            parser.error("profile App ID does not match " + info["CFBundleIdentifier"])
        team = profile.get("TeamIdentifier", [app_id.split(".")[0]])[0]
        entitlements["application-identifier"] = team + "." + info["CFBundleIdentifier"]
        ent_file = temp / "AniCh-entitlements.plist"
        ent_file.write_bytes(plistlib.dumps(entitlements))
        run(
            ["codesign", "--force", "--sign", args.identity, "--digest-algorithm=sha1,sha256", "--entitlements", ent_file, app],
            env,
        )
    elif args.signing == "appsync":
        ent_file = temp / "AniCh-appsync-entitlements.plist"
        ent_file.write_bytes(plistlib.dumps({"application-identifier": info["CFBundleIdentifier"], "get-task-allow": True}))
        run(
            ["codesign", "--force", "--sign", "-", "--digest-algorithm=sha1", "--timestamp=none", "--entitlements", ent_file, app],
            env,
        )

    signed = bool(args.identity) or args.signing == "appsync"
    if signed:
        run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", app], env)

    name = (
        "AniChNative-signed.ipa"
        if args.identity
        else ("AniChNative-iOS7-AppSync.ipa" if args.signing == "appsync" else "AniChNative-unsigned.ipa")
    )
    ipa = output / name
    package(app, ipa, output)
    versioned = output / name.replace("AniChNative-", f"AniChNative-{info['CFBundleShortVersionString']}-", 1)
    shutil.copy2(ipa, versioned)

    report = {
        "builtAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "sdk": str(sdk),
        "architectures": archs,
        "minimumOS": "7.0",
        "version": info["CFBundleShortVersionString"],
        "signed": signed,
        "signing": "provisioned" if args.identity else args.signing,
        "ipa": str(ipa),
        "versionedIPA": str(versioned),
        "app": str(app),
    }
    (output / "build-report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print("App:", app)
    print("IPA:", ipa)
    print("Versioned IPA:", versioned)


if __name__ == "__main__":
    main()
