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
    group("Animation", footer="Swipe left for more. Surprise Me plays a different one each time. "
                              "App Colors gives the liquid, smoke and embers the color of the app."),
    {"cell": "PSStaticTextCell", "cellClass": "GPAnimationCell", "height": 302},
    {"cell": "PSStaticTextCell", "cellClass": "GPSurpriseCell", "height": 70},
    {"cell": "PSLinkCell", "id": "perAppRow", "label": "Animation per App"},
    switch("colors", "App Colors"),
    group("Motion", footer="How the cards move, whichever animation you pick."),
    {"cell": "PSStaticTextCell", "cellClass": "GPMotionCell", "height": 104},
    {"cell": "PSStaticTextCell", "cellClass": "GPSpeedCell", "id": "speedRow", "label": "Speed"},
    group("Swiping", footer="The card reaches for the island while your finger still holds it. "
                             "To get an app back, touch and hold the island within 8 seconds."),
    switch("connect", "Connect While Dragging"),
    switch("spitBack", "Spit It Back"),
    group("Island", footer="With Full Belly, the island grows with every app and burps after three or more. "
                            "Sounds stay quiet in silent mode."),
    switch("belly", "Full Belly"),
    switch("haptics", "Haptics"),
    switch("sounds", "Sounds", on=False),
    group("Closing all", footer="Pinch the cards together with two fingers and let go. Spread your fingers to cancel. "
                                "With Hold a Card Up, one finger is enough: drag a card up and keep still. "
                                "With Black Hole, the cards circle the island before they go in."),
    switch("pinch", "Pinch to Close All"),
    switch("hold", "Hold a Card Up", on=False),
    switch("blackHole", "Black Hole"),
    switch("undo", "Bring Them Back"),
    switch("keepPlaying", "Keep the Playing App"),
    group("Stats", footer="Counted on this phone only."),
    {"cell": "PSStaticTextCell", "cellClass": "GPStatsCell", "height": 88},
    group(),
    {"cell": "PSButtonCell", "label": "Reset Settings", "action": "resetSettings"},
    {"cell": "PSButtonCell", "label": "Reset Stats", "action": "resetStats"},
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
