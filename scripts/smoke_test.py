#!/usr/bin/env python3
"""Exercise the installed app with awake-only sessions and an isolated fixture app."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import time


HOME = Path.home()
APP = HOME / "Applications/undercurrent.app/Contents/MacOS/undercurrent"
STATUS = HOME / "Library/Application Support/undercurrent/status.json"


def state():
    return json.loads(STATUS.read_text())


def command(*arguments):
    subprocess.run([str(APP), *arguments], check=True)


def wait_for(predicate, description, timeout=6):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        snapshot = state()
        if predicate(snapshot):
            return snapshot
        time.sleep(0.1)
    raise AssertionError(description + ": " + json.dumps(state(), ensure_ascii=False))


def inactive(snapshot):
    return not snapshot.get("wakeEnabled", snapshot["session"]["active"]) and not snapshot["session"]["active"] and not snapshot["keepAwake"]


def test_independent_controls():
    command("--blackout", "on")
    dark_only = wait_for(lambda s: s["dark"] and inactive(s), "Blackout without a wake assertion")
    assert len(dark_only["displays"]) == 2 and all(d["peak"] == 0 for d in dark_only["displays"])
    command("--start", "seconds", "2")
    wait_for(lambda s: s["dark"] and s["keepAwake"], "Blackout with wake assertion")
    expired = wait_for(lambda s: s["dark"] and inactive(s) and s["session"]["lastEndReason"] == "expired",
                       "Expiration must preserve blackout")
    assert all(d["peak"] == 0 for d in expired["displays"])
    command("--start", "indefinite")
    started = wait_for(lambda s: s["dark"] and s["keepAwake"], "Restart wake while dark")
    command("--restore")
    restored = wait_for(lambda s: not s["dark"] and s["keepAwake"], "Restore display without ending wake")
    assert restored["session"]["startedAt"] == started["session"]["startedAt"]
    assert all(d["peak"] > 0 for d in restored["displays"])
    command("--end")
    wait_for(lambda s: not s["dark"] and inactive(s), "Both controls off")
    print("PASS: all four combinations, blackout preserved on expiry, and wake preserved on display restore")



def test_multiple_app_targets():
    processes = []
    with tempfile.TemporaryDirectory(prefix="undercurrent-multi-fixture-") as directory:
        root = Path(directory)
        source = root / "main.swift"
        source.write_text('''import AppKit
final class Fixture: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        try! Data("ready".utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
let app = NSApplication.shared
let fixture = Fixture()
app.delegate = fixture
app.setActivationPolicy(.accessory)
app.run()
''')
        binary = root / "Fixture"
        subprocess.run(["xcrun", "swiftc", str(source), "-o", str(binary), "-framework", "AppKit"], check=True)
        identifiers = []
        try:
            for index in range(2):
                app = root / ("Fixture" + str(index) + ".app")
                executable = app / "Contents/MacOS/Fixture"
                executable.parent.mkdir(parents=True)
                shutil.copy2(binary, executable)
                identifier = "com.ygqwan.undercurrent.multi.fixture." + str(os.getpid()) + "." + str(index)
                identifiers.append(identifier)
                with (app / "Contents/Info.plist").open("wb") as output:
                    plistlib.dump({"CFBundleIdentifier": identifier, "CFBundleExecutable": "Fixture",
                                   "CFBundleName": "Multi App Fixture " + str(index), "CFBundlePackageType": "APPL", "LSUIElement": True}, output)
                ready = root / ("ready" + str(index))
                process = subprocess.Popen([str(executable), str(ready)])
                processes.append(process)
                deadline = time.monotonic() + 5
                while not ready.exists() and time.monotonic() < deadline:
                    assert process.poll() is None
                    time.sleep(0.1)
                assert ready.exists()
            command("--start", "apps", *identifiers)
            wait_for(lambda s: s["session"].get("runningApplicationCount") == 2, "Multiple targets start")
            processes[0].terminate()
            processes[0].wait(timeout=5)
            wait_for(lambda s: s["keepAwake"] and s["session"].get("runningApplicationCount") == 1,
                     "First target exit must preserve wake")
            processes[1].terminate()
            processes[1].wait(timeout=5)
            wait_for(lambda s: inactive(s) and s["session"]["lastEndReason"] == "applicationQuit",
                     "Last target exit ends wake")
            print("PASS: multiple app targets keep wake until the last selected app exits")
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=5)
            command("--end")
            wait_for(inactive, "Multiple fixture cleanup")



def method_entries(snapshot):
    return next(entry["submenu"] for entry in snapshot["menu"] if entry["title"] == "结束条件")



def test_saved_keeping_method():
    command("--configure", "minutes", "5")
    rejected = wait_for(lambda s: inactive(s) and "请先开启" in s["error"], "Off switch must reject editing")
    assert len(method_entries(rejected)) == 4
    assert all(not entry["enabled"] for entry in method_entries(rejected))
    assert not any(entry["title"] == "恢复亮度" for entry in rejected["menu"])
    assert not any("submenu" in entry and entry["title"].startswith("保持方式") for entry in rejected["menu"])
    command("--enable")
    enabled = wait_for(lambda s: s["wakeEnabled"], "Enable master before editing")
    assert all(entry["enabled"] for entry in method_entries(enabled))
    command("--configure", "minutes", "5")
    active = wait_for(lambda s: s["keepAwake"] and s["configuration"].get("durationSeconds") == 300,
                      "On switch permits configuration and updates session")
    assert 295 < active["session"]["remainingSeconds"] <= 300
    header = next(entry for entry in active["menu"] if entry["title"] == "休眠")
    assert header["statusBadge"]
    switch = next(entry for entry in active["menu"] if entry["title"] == "防止电脑自动休眠")
    assert switch["switchOn"] is True
    command("--disable")
    stopped = wait_for(lambda s: inactive(s) and s["configuration"]["durationSeconds"] == 300,
                       "Disabling preserves keeping method")
    assert all(not entry["enabled"] for entry in method_entries(stopped))
    assert next(entry for entry in stopped["menu"] if entry["title"] == "休眠")["statusBadge"] == "已关闭"
    command("--enable")
    wait_for(lambda s: s["wakeEnabled"], "Re-enable before updating timer")
    command("--configure", "seconds", "2")
    wait_for(lambda s: s["keepAwake"] and s["configuration"]["durationSeconds"] == 2, "Update running timer")
    expired = wait_for(lambda s: inactive(s) and s["session"]["lastEndReason"] == "expired"
                       and s["configuration"]["durationSeconds"] == 2, "Expiration preserves method")
    assert all(not entry["enabled"] for entry in method_entries(expired))
    print("PASS: native cascading menu, switch rendering, on-only editing, header badge, and expiration")


def run(with_blackout=False):
    initial = state()
    assert initial.get("ready"), "Install and start the new app before running smoke tests"
    assert inactive(initial) and not initial["dark"], "End the current session before running smoke tests"
    fixture = None
    try:
        test_saved_keeping_method()
        if with_blackout:
            test_independent_controls()
        command("--start", "indefinite")
        wait_for(lambda s: s["session"]["active"] and s["keepAwake"] and not s["dark"], "Indefinite session")
        command("--end")
        wait_for(inactive, "Manual end releases the power assertion")
        print("PASS: indefinite awake session and manual end")

        command("--start", "seconds", "2")
        wait_for(lambda s: s["session"]["active"] and s["session"]["kind"] == "duration", "Timed session starts")
        wait_for(lambda s: inactive(s) and s["session"]["lastEndReason"] == "expired", "Timed session expires")
        print("PASS: timed expiration releases the power assertion")

        with tempfile.TemporaryDirectory(prefix="undercurrent-session-fixture-") as directory:
            root = Path(directory)
            app = root / "SessionFixture.app"
            executable = app / "Contents/MacOS/SessionFixture"
            executable.parent.mkdir(parents=True)
            identifier = "com.ygqwan.undercurrent.fixture." + str(os.getpid())
            with (app / "Contents/Info.plist").open("wb") as output:
                plistlib.dump({"CFBundleIdentifier": identifier, "CFBundleExecutable": "SessionFixture",
                               "CFBundleName": "undercurrent Test Fixture", "CFBundlePackageType": "APPL",
                               "LSUIElement": True}, output)
            source = root / "main.swift"
            source.write_text('''import AppKit
final class Fixture: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        try! Data("ready".utf8).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
let app = NSApplication.shared
let fixture = Fixture()
app.delegate = fixture
app.setActivationPolicy(.accessory)
app.run()
''')
            subprocess.run(["xcrun", "swiftc", str(source), "-o", str(executable), "-framework", "AppKit"], check=True)
            ready = root / "ready"
            fixture = subprocess.Popen([str(executable), str(ready)])
            deadline = time.monotonic() + 5
            while not ready.exists() and time.monotonic() < deadline:
                assert fixture.poll() is None, "Fixture failed to launch"
                time.sleep(0.1)
            assert ready.exists(), "Fixture did not initialize"
            command("--start", "app", identifier)
            wait_for(lambda s: s["session"].get("bundleID") == identifier and s["keepAwake"], "App session starts")
            fixture.terminate()
            fixture.wait(timeout=5)
            fixture = None
            wait_for(lambda s: inactive(s) and s["session"]["lastEndReason"] == "applicationQuit", "App exit ends the session")
            print("PASS: app session ends when its isolated target exits")
        test_multiple_app_targets()
    finally:
        if fixture is not None and fixture.poll() is None:
            fixture.terminate()
            fixture.wait(timeout=5)
        command("--end")
        command("--restore")
        wait_for(lambda s: inactive(s) and not s["dark"], "Smoke cleanup")
    final = state()
    assert final["ready"] and not final["dark"] and not final["error"]
    print("PASS: app remains ready with normal displays and no wake assertion")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--with-blackout", action="store_true")
    run(parser.parse_args().with_blackout)
