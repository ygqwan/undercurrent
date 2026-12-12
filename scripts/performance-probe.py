#!/usr/bin/env python3
"""Measure an installed process without manipulating its menu or wake session."""
import argparse
import json
import subprocess
import time
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--seconds", type=float, default=30)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
status = Path.home() / "Library/Application Support/undercurrent/status.json"
before = json.loads(status.read_text())
pid = before["pid"]
def cpu(text):
    total = 0.0
    for part in text.split(":"):
        total = total * 60 + float(part)
    return total
def reading():
    values = subprocess.check_output(["ps", "-p", str(pid), "-o", "time=,rss="], text=True).strip().split()
    return cpu(values[0]), int(values[1])
first = reading()
start = time.monotonic()
time.sleep(args.seconds)
last = reading()
elapsed = time.monotonic() - start
after = json.loads(status.read_text())
assert after["pid"] == pid, "The app restarted during measurement"
result = {"pid": pid, "seconds": elapsed, "cpuSeconds": last[0] - first[0], "cpuPercent": 100 * (last[0] - first[0]) / elapsed,
          "rssStartMiB": first[1] / 1024, "rssEndMiB": last[1] / 1024,
          "menuOpenAtStart": before["menuTracking"], "menuOpenAtEnd": after["menuTracking"],
          "performanceStart": before.get("performance"), "performanceEnd": after.get("performance")}
args.output.parent.mkdir(parents=True, exist_ok=True)
args.output.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result))
