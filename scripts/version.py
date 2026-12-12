#!/usr/bin/env python3
"""Manage the release version and monotonic macOS build number without Git writes."""
import argparse
import json
import plistlib
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION_FILE = ROOT / "version.json"
PLIST_FILE = ROOT / "Resources/Info.plist"
PATTERN = r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*))?"


def read():
    data = json.loads(VERSION_FILE.read_text())
    if not isinstance(data.get("version"), str) or not re.fullmatch(PATTERN, data["version"]):
        raise ValueError("版本必须是 1.0 或 1.0.1 这样的两段/三段数字")
    if type(data.get("build")) is not int or data["build"] < 1:
        raise ValueError("build 必须是正整数")
    return data


def write(data):
    plist = plistlib.loads(PLIST_FILE.read_bytes())
    plist["CFBundleShortVersionString"] = data["version"]
    plist["CFBundleVersion"] = str(data["build"])
    PLIST_FILE.write_bytes(plistlib.dumps(plist, sort_keys=False))
    VERSION_FILE.write_text(json.dumps(data, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    show = commands.add_parser("show")
    show.add_argument("--field", choices=["version", "build", "tag"])
    check = commands.add_parser("check")
    check.add_argument("--tag")
    commands.add_parser("sync")
    update = commands.add_parser("set")
    update.add_argument("version")
    bump = commands.add_parser("bump")
    bump.add_argument("part", choices=["major", "minor", "patch", "build"])
    args = parser.parse_args()
    data = read()
    if args.command == "check":
        plist = plistlib.loads(PLIST_FILE.read_bytes())
        if plist.get("CFBundleShortVersionString") != data["version"] or plist.get("CFBundleVersion") != str(data["build"]):
            raise ValueError("Info.plist 与 version.json 不一致，请运行 python3 scripts/version.py sync")
        if args.tag is not None and args.tag != "v" + data["version"]:
            raise ValueError("标签必须与版本一致：v" + data["version"])
        print("版本校验通过：v%s (build %s)" % (data["version"], data["build"]))
    elif args.command == "show":
        if args.field == "tag":
            print("v" + data["version"])
        elif args.field:
            print(data[args.field])
        else:
            print(json.dumps(data, indent=2))
    else:
        if args.command == "set":
            if not re.fullmatch(PATTERN, args.version):
                raise ValueError("无效版本：" + args.version)
            data["version"] = args.version
            data["build"] += 1
        elif args.command == "bump":
            if args.part != "build":
                parts = [int(p) for p in data["version"].split(".")]
                parts += [0] * (3 - len(parts))
                index = {"major": 0, "minor": 1, "patch": 2}[args.part]
                parts[index] += 1
                for i in range(index + 1, 3):
                    parts[i] = 0
                data["version"] = ".".join(str(p) for p in parts[:3 if args.part == "patch" else 2])
            data["build"] += 1
        write(data)
        print("版本已同步：v%s (build %s)" % (data["version"], data["build"]))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, json.JSONDecodeError) as exc:
        raise SystemExit(str(exc))
