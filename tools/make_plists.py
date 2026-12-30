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
    group(),
    switch("enabled", "Enabled"),
    # Rows of our own kind have no "key": iOS would print the saved value on top of them.
    group("Animation", footer="Swipe left for more. Surprise Me plays a different one each time."),
    {"cell": "PSStaticTextCell", "cellClass": "GPAnimationCell", "height": 302},
    {"cell": "PSStaticTextCell", "cellClass": "GPSurpriseCell", "height": 70},
    group("Motion", footer="How the cards move, whichever animation you pick."),
    {"cell": "PSStaticTextCell", "cellClass": "GPMotionCell", "height": 104},
    {"cell": "PSStaticTextCell", "cellClass": "GPSpeedCell", "id": "speedRow", "label": "Speed"},
    group("Swiping", footer="The card reaches for the island while your finger still holds it."),
    switch("connect", "Connect While Dragging"),
    switch("haptics", "Haptics"),
    group("Closing all", footer="Pinch the cards together with two fingers and let go. Spread your fingers to cancel. "
                                "With Hold a Card Up, one finger is enough: drag a card up and keep still."),
    switch("pinch", "Pinch to Close All"),
    switch("hold", "Hold a Card Up", on=False),
    switch("undo", "Bring Them Back"),
    switch("keepPlaying", "Keep the Playing App"),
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
