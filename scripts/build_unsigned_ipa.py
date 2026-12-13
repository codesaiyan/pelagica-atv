#!/usr/bin/env python3
"""Build an unsigned Apple TV IPA.

Only the IPA lands in .build. Build intermediates go to the temporary
directory and are removed.

The output is not signed, so the Apple TV will reject it as is. Sign it
with your own identity before installation.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCHEME = "Pelagica"
DESTINATION = "tvOS"
VTOOL_PLATFORM = "TVOS"
SUPPORTED_PLATFORM = "AppleTVOS"
BUNDLE_ID = "app.pelagica.atv.Pelagica"
REQUIRED_FRAMEWORKS = ("AetherLibavformat.framework",)
SCRATCH = Path(tempfile.gettempdir()) / "pelagica-unsigned-build"
DERIVED_DATA = SCRATCH / "DerivedData"
MACHO_MAGICS = {
    b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe",
    b"\xca\xfe\xba\xbf", b"\xfe\xed\xfa\xcf", b"\xfe\xed\xfa\xce",
}


def command(args, *, timeout=120):
    process = subprocess.Popen(
        args, cwd=ROOT, env=build_environment(), start_new_session=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    try:
        output, _ = process.communicate(timeout=timeout)
    except BaseException:
        try:
            os.killpg(process.pid, signal.SIGTERM)
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        except ProcessLookupError:
            pass
        raise
    text = output.decode(errors="replace")
    if process.returncode:
        tail = "\n".join(text.strip().splitlines()[-25:])
        raise RuntimeError(f"{Path(args[0]).name} failed ({process.returncode}):\n{tail}")
    return text


def build_environment():
    # Keep machine-local overrides (ARCHS, CODE_SIGN_*, SDKROOT) out of the build.
    allowed = {"PATH", "HOME", "USER", "LOGNAME", "TMPDIR", "DEVELOPER_DIR", "LANG", "LC_ALL"}
    return {key: value for key, value in os.environ.items() if key in allowed}


def verify_info(info):
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise ValueError(f"Unexpected bundle identifier: {info.get('CFBundleIdentifier')}")
    if info.get("CFBundleSupportedPlatforms") != [SUPPORTED_PLATFORM]:
        raise ValueError("App must contain an Apple TV device slice")
    version = (info.get("CFBundleShortVersionString"), info.get("CFBundleVersion"))
    if not all(version):
        raise ValueError("App is missing its version identity")
    return version


def macho_files(app):
    result = []
    for path in sorted(app.rglob("*")):
        if path.is_file() and not path.is_symlink():
            with path.open("rb") as stream:
                if stream.read(4) in MACHO_MAGICS:
                    result.append(path)
    if not result:
        raise ValueError("App contains no Mach-O executables")
    return result


def verify_and_unsign(app):
    info = plistlib.loads((app / "Info.plist").read_bytes())
    version = verify_info(info)
    if list(app.rglob("*.appex")):
        raise ValueError("Unexpected app extension set")
    if list(app.rglob("embedded.mobileprovision")):
        raise ValueError("Unsigned output must not contain provisioning profiles")
    binaries = macho_files(app)
    if app / info.get("CFBundleExecutable", "") not in binaries:
        raise ValueError("Missing app executable")
    present = {path.parent.name for path in binaries if path.parent.suffix == ".framework"}
    for framework in REQUIRED_FRAMEWORKS:
        if framework not in present:
            raise ValueError(f"Missing embedded framework: {framework}")
    by_name = {binary.name: binary for binary in binaries}
    for binary in binaries:
        archs = command(["xcrun", "lipo", "-archs", str(binary)]).strip().split()
        if "arm64" not in archs or not set(archs) <= {"arm64", "arm64e"}:
            raise ValueError(f"Expected ARM device slices: {binary.name}")
        build = command(["xcrun", "vtool", "-show-build", str(binary)])
        # Older vendor binaries carry LC_VERSION_MIN_TVOS instead of LC_BUILD_VERSION.
        platforms = re.findall(r"^\s*platform\s+(\S+)", build, re.MULTILINE)
        platforms = platforms or re.findall(r"cmd LC_VERSION_MIN_(\w+)", build)
        if not platforms or set(platforms) != {VTOOL_PLATFORM}:
            raise ValueError(f"Wrong Mach-O platform: {binary.name}")
        links = command(["xcrun", "otool", "-L", "-arch", "all", str(binary)])
        for line in links.splitlines()[1:]:
            if not line.startswith(("\t", " ")):
                continue
            link = line.strip().split(" (", 1)[0]
            if link.startswith(("/System/Library/", "/usr/lib/", "/System/iOSSupport/")):
                continue
            relative = Path(link.removeprefix("@rpath/"))
            if not link.startswith("@rpath/") or ".." in relative.parts:
                raise ValueError(f"Unresolved embedded dependency in {binary.name}: {link}")
            if relative.name not in by_name:
                raise ValueError(f"Missing embedded dependency for {binary.name}: {link}")
        # Vendor frameworks may arrive signed even with app signing disabled.
        command(["codesign", "--remove-signature", str(binary)])
        if "LC_CODE_SIGNATURE" in command(["xcrun", "otool", "-l", "-arch", "all", str(binary)]):
            raise ValueError(f"Signature remains in {binary.name}")
    for signature in app.rglob("_CodeSignature"):
        if signature.is_symlink() or not signature.is_dir():
            raise ValueError("Unexpected signature metadata")
        shutil.rmtree(signature)
    return {**info, "verifiedVersion": version, "binaryCount": len(binaries)}


def clear_stale_work():
    # A run killed with SIGKILL leaves its staging folder behind.
    for leftover in SCRATCH.glob("run-*"):
        shutil.rmtree(leftover, ignore_errors=True)


def build(output):
    DERIVED_DATA.mkdir(parents=True, exist_ok=True)
    clear_stale_work()
    work = Path(tempfile.mkdtemp(prefix="run-", dir=SCRATCH))
    base = [
        "xcodebuild", "-project", "Pelagica.xcodeproj", "-scheme", SCHEME,
        "-configuration", "Release", "-destination", f"generic/platform={DESTINATION}",
        "-derivedDataPath", str(DERIVED_DATA),
        "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGN_IDENTITY=",
        "DEVELOPMENT_TEAM=", "PROVISIONING_PROFILE_SPECIFIER=", "ARCHS=arm64",
    ]
    try:
        print(f"Building {SCHEME} for {DESTINATION}...", flush=True)
        command(base + ["build"], timeout=3600)
        settings = json.loads(command(base + ["-showBuildSettings", "-json"], timeout=180))
        matches = [row["buildSettings"] for row in settings if row["target"] == SCHEME]
        if len(matches) != 1:
            raise ValueError("Expected exactly one app build target")
        app_path = Path(matches[0]["TARGET_BUILD_DIR"]) / matches[0]["FULL_PRODUCT_NAME"]
        if not app_path.is_relative_to(DERIVED_DATA) or not app_path.is_dir():
            raise ValueError("Built app must belong to this invocation")
        payload = work / "Payload"
        payload.mkdir()
        app = payload / app_path.name
        command(["ditto", str(app_path), str(app)])
        info = verify_and_unsign(app)
        ipa = work / output.name
        command(["ditto", "-c", "-k", "--norsrc", "--keepParent", str(payload), str(ipa)])
        with zipfile.ZipFile(ipa) as archive:
            if archive.testzip() is not None or not all(
                name.startswith("Payload/") and ".." not in Path(name).parts
                for name in archive.namelist()
            ):
                raise ValueError("Invalid IPA archive layout or checksum")
            verify_info(plistlib.loads(archive.read(f"Payload/{app.name}/Info.plist")))
        output.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(ipa, output)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    short, build_id = info["verifiedVersion"]
    print(f"Unsigned IPA: {output}", flush=True)
    print(f"{info['CFBundleIdentifier']} {short} ({build_id}), "
          f"{info['binaryCount']} binaries, {output.stat().st_size // 1024 // 1024} MB", flush=True)
    print("Sign it with your own identity before installation.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output", type=Path,
        default=ROOT / f".build/{SCHEME}-{DESTINATION}-unsigned.ipa",
    )
    args = parser.parse_args()
    args.output = args.output.resolve()

    def interrupted(signum, _frame):
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
    if args.output.exists() and not args.output.is_file():
        parser.error(f"Output path is not a file: {args.output}")
    SCRATCH.mkdir(parents=True, exist_ok=True)
    with (SCRATCH / "build.lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            parser.error("Another unsigned build owns this checkout; wait for it to finish")
        build(args.output)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        print(f"Unsigned build failed: {error}", file=sys.stderr)
        raise SystemExit(1)
