"""Writes the settings page and the other property lists. The version comes from the control file."""
import plistlib
import re
from pathlib import Path

root = Path(__file__).resolve().parent.parent
version = re.search(r"^Version: (.+)$", (root / "layout/DEBIAN/control").read_text(), re.M).group(1)


def group(label=None, footer=None):
    row = {"cell": "PSGroupCell"}
    if label:
        row["label"] = label
    if footer:
        row["footerText"] = footer
    return row


def switch(key, label, on=True):  # defaults must match src/GPPrefs.m
    return {"cell": "PSSwitchCell", "key": key, "label": label, "default": on,
            "defaults": "com.swallow.tweak", "PostNotification": "com.swallow.tweak/changed"}


items = [
    group(footer="Swipe an app up in the App Switcher and the island swallows it. "
                 "Without a Dynamic Island, the notch or the top edge does."),
    switch("enabled", "Enabled"),
    group(footer="The card stretches and sticks to the island while your finger still holds it."),
    switch("connect", "Connect While Dragging"),
    group("Close all", footer="Pinch the cards together with two fingers. They all lean into the island. "
                              "Let go to close them, or spread your fingers to cancel."),
    switch("pinch", "Pinch to Close All"),
    group(footer="The one-finger way: drag a card up and keep still until it says “Let go to close all”."),
    switch("hold", "Hold a Card Up", on=False),
    group(footer="Waits five seconds before the apps really close, so “Bring them back” returns them just as they were."),
    switch("undo", "Bring Them Back"),
    group(footer="Closing all leaves the app that is playing music or a podcast."),
    switch("keepPlaying", "Keep the Playing App"),
    group("Speed"),
    {"cell": "PSSegmentCell", "key": "speed", "default": 1.0, "defaults": "com.swallow.tweak",
     "PostNotification": "com.swallow.tweak/changed", "validValues": [0.5, 1.0, 1.5], "validTitles": ["Slow", "Normal", "Fast"]},
    group(),
    switch("haptics", "Haptics"),
    group(),
    {"cell": "PSButtonCell", "label": "Reset Settings", "action": "resetSettings"},
]


def write(path, value):
    path = root / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(plistlib.dumps(value))


write("src/Prefs/Resources/Root.plist", {"title": "Swallow", "items": items})
write("src/Prefs/Resources/Info.plist", {
    "CFBundleDevelopmentRegion": "en", "CFBundleExecutable": "SwallowPrefs", "CFBundleIdentifier": "com.swallow.tweak.prefs",
    "CFBundleDisplayName": "Swallow",
    "CFBundleInfoDictionaryVersion": "6.0", "CFBundlePackageType": "BNDL", "CFBundleShortVersionString": version,
    "CFBundleVersion": "1", "NSPrincipalClass": "GPRootListController"})
write("layout/Library/PreferenceLoader/Preferences/Swallow.plist", {"entry": {
    "bundle": "SwallowPrefs", "cell": "PSLinkCell", "detail": "GPRootListController", "icon": "icon.png",
    "isController": True, "label": "Swallow"}})
