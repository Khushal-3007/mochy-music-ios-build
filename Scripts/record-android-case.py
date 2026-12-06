"""Capture one explicitly selected interaction on the Android reference emulator."""

import argparse
import json
import re
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path
from xml.etree import ElementTree


def capture(args):
    assert re.fullmatch(r"emulator-\d+", args.serial), "Use a dedicated Android emulator"
    assert re.fullmatch(r"[a-zA-Z0-9_-]+", args.case), "Use a file-safe case ID"
    if args.text:
        assert re.fullmatch(r"[a-zA-Z0-9_-]+", args.text), "Use an alphanumeric fixture"
    if args.track_link:
        assert re.fullmatch(r"[a-zA-Z0-9_-]{11}", args.track_link), "Use a YouTube video ID"
    args.out.mkdir(parents=True, exist_ok=True)
    destination = args.out / args.case
    destination.mkdir()
    prefix = f"/sdcard/mochy-parity-{args.case}"
    command = [str(args.adb), "-s", args.serial]

    def adb(*parts, timeout=45):
        return subprocess.run(command + list(parts), check=True, capture_output=True, timeout=timeout).stdout

    def snapshot(state):
        png = adb("exec-out", "screencap", "-p")
        assert png.startswith(b"\x89PNG\r\n\x1a\n"), state
        (destination / f"{state}.png").write_bytes(png)
        xml_name = prefix + ".xml"
        adb("shell", "rm", "-f", xml_name)
        adb("shell", "uiautomator", "dump", "--compressed", xml_name)
        document = adb("exec-out", "cat", xml_name)
        root = ElementTree.fromstring(document)
        (destination / f"{state}.xml").write_bytes(document)
        return root

    if not args.launch and not args.track_link:
        before = snapshot("before")
        if args.label:
            matches = set()
            for item in before.iter("node"):
                if item.get("package") != args.package or item.get("enabled") != "true":
                    continue
                names = (item.get("text"), item.get("content-desc"), item.get("resource-id"))
                if args.label in names:
                    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", item.get("bounds", ""))
                    if match:
                        left, top, right, bottom = map(int, match.groups())
                        matches.add(((left + right) // 2, (top + bottom) // 2))
            assert len(matches) == 1, f"Expected one visible {args.label!r}, got {sorted(matches)}"
            x, y = matches.pop()
        elif args.tap:
            assert any(item.get("package") == args.package for item in before.iter("node")), "Mochy is not visible"
            x, y = args.tap
        else:
            assert any(item.get("package") == args.package for item in before.iter("node")), "Mochy is not visible"

    mp4_name = prefix + ".mp4"
    with (destination / "recording.log").open("wb") as log:
        recorder = subprocess.Popen(
            command + ["shell", "screenrecord", "--size", "720x1560", "--time-limit", "10", mp4_name],
            stdout=log, stderr=subprocess.STDOUT,
        )
        try:
            time.sleep(1)
            if args.track_link:
                result = adb("shell", "am", "start", "-W", "-a", "android.intent.action.VIEW",
                             "-d", "https://youtu.be/" + args.track_link, "-p", args.package)
                (destination / "launch.txt").write_bytes(result)
                assert b"Status: ok" in result, result
            elif args.launch:
                result = adb("shell", "am", "start", "-W", "-a", "android.intent.action.MAIN",
                             "-c", "android.intent.category.LAUNCHER",
                             "-n", args.package + "/com.mochyy.mochymusic.MainActivity")
                (destination / "launch.txt").write_bytes(result)
                assert b"Status: ok" in result, result
            elif args.back:
                adb("shell", "input", "keyevent", "KEYCODE_BACK")
            elif args.swipe:
                adb("shell", "input", "swipe", *(str(value) for value in args.swipe))
            elif args.text:
                adb("shell", "input", "text", args.text)
            else:
                adb("shell", "input", "tap", str(x), str(y))
            time.sleep(2)
            snapshot("after")
        finally:
            if recorder.wait(timeout=20) == 0:
                adb("pull", mp4_name, str(destination / "interaction.mp4"))
    assert (destination / "interaction.mp4").stat().st_size > 0, "No interaction recording"
    (destination / "case.json").write_text(json.dumps({
        "case": args.case,
        "recorded_utc": datetime.now(timezone.utc).isoformat(),
        "emulator": args.serial,
        "package": args.package,
        "action": "track link" if args.track_link else "launch" if args.launch else "back" if args.back else "swipe" if args.swipe else "text" if args.text else "tap",
        "label": args.label,
        "tap": None if args.launch or args.track_link or args.back or args.swipe or args.text else [x, y],
        "swipe": args.swipe,
        "text": args.text,
        "track video ID": args.track_link,
    }, indent=2) + "\n", encoding="utf-8")
    print(destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", required=True, type=Path)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--package", default="com.mochyy.mochymusic.fast")
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--case", required=True)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--launch", action="store_true")
    action.add_argument("--track-link", metavar="VIDEO_ID")
    action.add_argument("--label")
    action.add_argument("--tap", type=int, nargs=2, metavar=("X", "Y"))
    action.add_argument("--back", action="store_true")
    action.add_argument("--swipe", type=int, nargs=5, metavar=("X1", "Y1", "X2", "Y2", "MS"))
    action.add_argument("--text", metavar="FIXTURE")
    capture(parser.parse_args())
