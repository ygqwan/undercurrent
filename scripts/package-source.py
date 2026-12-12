#!/usr/bin/env python3
"""Include buildable source and licenses, excluding runtime data and local archives."""
import argparse
import json
import tarfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("output", type=Path)
args = parser.parse_args()
version = json.loads((root / "version.json").read_text())["version"]
paths = ["Package.swift", "version.json", "README.md", "AGENTS.md", "LICENSE", "NOTICE", "CONTRIBUTING.md", "THIRD_PARTY_NOTICES.md",
         ".gitignore", ".github", "Sources", "Tests", "Resources", "scripts", "docs", "build.sh", "start.sh"]
def keep(member):
    if "__pycache__" in member.name or member.name.endswith(".pyc") or member.name.endswith(".DS_Store"):
        return None
    return member
with tarfile.open(args.output, "w:gz") as archive:
    for name in paths:
        archive.add(root / name, arcname=f"undercurrent-{version}/{name}", filter=keep)
print(args.output)
