#!/usr/bin/env python3
"""Smoke test of the camera example on one Android device (debug build installed).

Usage: ANDROID_SERIAL=<serial> scripts/android_smoke.py
Taps fixed screen positions and counts the JPEGs the app writes. uiautomator
cannot dump a screen with a live preview, so the positions match the example's
layout on a 1080x2400 portrait screen with gesture navigation.
"""
raise SystemExit("Out of date: the example screen was redesigned; update the tap positions first.")

import os
import re
import subprocess
import time

ADB = os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")
APP = "dev.reframe.reframe_camera_example"


def adb(*args):
    return subprocess.run([ADB, *args], capture_output=True, text=True, timeout=60).stdout


def focused():
    return APP in "".join(
        line for line in adb("shell", "dumpsys", "window").splitlines() if "mCurrentFocus" in line
    )


CONTROLS = {
    "Torch": (346, 2110),
    "Take photo": (550, 2110),
    "Automatic capture": (750, 2110),
    "Switch camera": (936, 2110),
    "Camera2": (758, 2252),
}
SHOTS = os.environ.get("SHOTS")  # optional folder for screenshots


def tap(name):
    if not focused():
        raise SystemExit("The example app is not in front; stopping without tapping.")
    adb("shell", "input", "tap", *map(str, CONTROLS[name]))


def shot(name):
    if SHOTS and focused():
        with open(os.path.join(SHOTS, f"{name}.png"), "wb") as out:
            subprocess.run([ADB, "exec-out", "screencap", "-p"], stdout=out, timeout=60)


def photos():
    listing = adb("shell", "run-as", APP, "ls", "files/reframe_captures")
    return sum(name.endswith(".jpg") for name in listing.split())


def expect(step, before, added, seconds=8):
    time.sleep(seconds)
    got = photos() - before
    print(f"{'PASS' if got == added else 'FAIL'}  {step}: {got} new photo(s), expected {added}")


def launch():
    adb("shell", "am", "start", "-n", f"{APP}/.MainActivity")
    time.sleep(8)


adb("shell", "pm", "grant", APP, "android.permission.CAMERA")
for backend in ("CameraX", "Camera2"):
    adb("shell", "am", "force-stop", APP)
    launch()
    if backend == "Camera2":
        tap("Camera2")
        time.sleep(8)
    print(f"--- {backend}")
    shot(f"{backend}-preview")
    before = photos()
    tap("Take photo")
    expect("manual capture", before, 1)
    before = photos()
    tap("Automatic capture")
    expect("auto capture (needs a steady, lit, textured scene)", before, 1, 12)
    shot(f"{backend}-auto")
    adb("shell", "input", "keyevent", "HOME")
    time.sleep(4)
    launch()
    before = photos()
    tap("Take photo")
    expect("capture after background and resume", before, 1)
    launch()
    adb("shell", "input", "swipe", "90", "1958", "400", "1958", "400")
    time.sleep(3)
    shot(f"{backend}-zoom")
    tap("Torch")
    time.sleep(3)
    shot(f"{backend}-torch")
    tap("Torch")
    time.sleep(1)
    before = photos()
    tap("Switch camera")
    time.sleep(8)
    # No screenshot here: the front camera may show a person.
    tap("Take photo")
    expect("front camera capture", before, 1)

log = adb("logcat", "-d", "-t", "2000")
crashes = [l for l in log.splitlines() if re.search(r"FATAL EXCEPTION|E/?\s?flutter|Fatal signal", l)]
print(f"crash or Flutter error lines: {len(crashes)}")
print("\n".join(crashes[:10]))
