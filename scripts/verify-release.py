#!/usr/bin/env python3
"""Verify the actual distributable app, source archive, DMG and SHA-256 manifest."""
import hashlib
import json
import plistlib
import subprocess
import tarfile
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
version = json.loads((root / "version.json").read_text())
name = "undercurrent-" + version["version"]
directory = root / "build/releases" / version["version"]
expected = {name + "-macos-universal.zip", name + "-macos-universal.dmg", name + "-source.tar.gz"}
checksums = {}
for line in (directory / "SHA256SUMS").read_text().splitlines():
    digest, filename = line.split(maxsplit=1)
    checksums[filename.strip()] = digest
assert set(checksums) == expected, "Checksum list must contain exactly the release artifacts"
for filename, digest in checksums.items():
    assert hashlib.sha256((directory / filename).read_bytes()).hexdigest() == digest, filename

def verify_app(app):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    assert info["CFBundleIdentifier"] == "com.ygqwan.undercurrent"
    assert info["CFBundleShortVersionString"] == version["version"]
    assert info["CFBundleVersion"] == str(version["build"])
    assert info["LSMinimumSystemVersion"] == "13.0"
    binary = app / "Contents/MacOS/undercurrent"
    architectures = subprocess.check_output(["xcrun", "lipo", "-archs", str(binary)], text=True).split()
    assert set(architectures) == {"arm64", "x86_64"}, architectures
    subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
    assert (app / "Contents/Resources/LICENSE").read_bytes() == (root / "LICENSE").read_bytes()
    assert (app / "Contents/Resources/NOTICE").exists()

with tempfile.TemporaryDirectory(prefix="undercurrent-release-check-") as temporary:
    temp = Path(temporary)
    extracted = temp / "zip"
    subprocess.run(["ditto", "-x", "-k", str(directory / (name + "-macos-universal.zip")), str(extracted)], check=True)
    verify_app(extracted / "undercurrent.app")
    assert (extracted / "安装说明.txt").exists()
    dmg = directory / (name + "-macos-universal.dmg")
    subprocess.run(["hdiutil", "verify", str(dmg)], check=True, stdout=subprocess.DEVNULL)
    mount = temp / "dmg"
    mount.mkdir()
    subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-mountpoint", str(mount), str(dmg)], check=True, stdout=subprocess.DEVNULL)
    try:
        verify_app(mount / "undercurrent.app")
        assert (mount / "Applications").is_symlink()
    finally:
        subprocess.run(["hdiutil", "detach", str(mount)], check=True, stdout=subprocess.DEVNULL)
with tarfile.open(directory / (name + "-source.tar.gz")) as archive:
    names = archive.getnames()
    prefix = name + "/"
    for path in ["LICENSE", "NOTICE", "README.md", "Package.swift", "version.json", "Sources/Undercurrent/main.swift", "scripts/build.sh"]:
        assert prefix + path in names, path
    assert not any("/.git/" in path or "/reference/" in path or "/archive/" in path for path in names)
print("PASS: version, universal architectures, signatures, licenses, ZIP/DMG, source and checksums")
