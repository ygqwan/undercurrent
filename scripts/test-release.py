#!/usr/bin/env python3
"""Exercise version maintenance in temporary projects; never change the working version."""
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

class VersionCommandsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="undercurrent-version-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        (self.root / "scripts").mkdir()
        (self.root / "Resources").mkdir()
        shutil.copy2(ROOT / "scripts/version.py", self.root / "scripts/version.py")
        (self.root / "version.json").write_text(json.dumps({"version": "1.0", "build": 18}))
        (self.root / "Resources/Info.plist").write_bytes(plistlib.dumps({"CFBundleShortVersionString": "1.0", "CFBundleVersion": "18"}))

    def command(self, *arguments, success=True):
        result = subprocess.run([sys.executable, str(self.root / "scripts/version.py"), *arguments], text=True, capture_output=True)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result

    def test_patch_minor_and_build_remain_in_sync(self):
        self.command("bump", "patch")
        self.assertEqual(json.loads((self.root / "version.json").read_text()), {"version": "1.0.1", "build": 19})
        self.command("check", "--tag", "v1.0.1")
        self.command("bump", "minor")
        self.command("bump", "build")
        self.command("check", "--tag", "v1.1")
        self.assertEqual(json.loads((self.root / "version.json").read_text()), {"version": "1.1", "build": 21})

    def test_tag_mismatch_and_invalid_version_fail_without_mutation(self):
        before = (self.root / "version.json").read_bytes()
        self.command("check", "--tag", "v1.1", success=False)
        self.command("set", "1.1-beta.1", success=False)
        self.command("set", "01.0", success=False)
        self.assertEqual(before, (self.root / "version.json").read_bytes())

    def test_plist_drift_is_detected_and_sync_repairs_it(self):
        (self.root / "Resources/Info.plist").write_bytes(plistlib.dumps({"CFBundleShortVersionString": "9.9", "CFBundleVersion": "1"}))
        self.command("check", success=False)
        self.command("sync")
        self.command("check", "--tag", "v1.0")

    def test_explicit_version_increments_build(self):
        self.command("set", "2.0")
        self.command("check", "--tag", "v2.0")
        self.assertEqual(json.loads((self.root / "version.json").read_text())["build"], 19)

if __name__ == "__main__":
    unittest.main()
