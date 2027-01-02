#!/bin/bash
# Tries Swallow in the SpringBoard of simulated iPhones, on a Mac with Xcode. Pictures and logs go to $OUT.
# ONLY=testPage runs one test instead of all, for a quick look.
# PICK=0 tries only the newest iOS version, 1 the one before, and so on.
cd "$(dirname "$0")/../../.."
OUT="${OUT:-/tmp/swallow-sim}"; mkdir -p "$OUT"
xcrun -sdk iphonesimulator clang -target $(uname -m)-apple-ios15.0-simulator -dynamiclib -fobjc-arc -g -include tools/tests/sim/log.h \
  -Itools/tests/sim -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation -framework AudioToolbox $(for i in $(seq 0 12); do echo "-Wl,-sectcreate,__TEXT,sound_$i,assets/sound_$i.wav"; done) -Wno-objc-method-access -Wno-undeclared-selector \
  -o "$OUT/swallow.dylib" src/*.m tools/tests/sim/harness.m -x c src/GPShape.c src/GPEffect.c src/GPMotion.c 2> "$OUT/compile.txt" || { cat "$OUT/compile.txt"; exit 1; }
P="$OUT/SwallowPrefs.bundle"; mkdir -p "$P"; python3 tools/make_plists.py; cp src/Prefs/Resources/* "$P/"
xcrun -sdk iphonesimulator clang -target $(uname -m)-apple-ios15.0-simulator -dynamiclib -fobjc-arc -g -Itools/tests/sim -undefined dynamic_lookup \
  -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation -o "$P/SwallowPrefs" src/Prefs/*.m -x c src/Prefs/*.c \
  2>> "$OUT/compile.txt" || { cat "$OUT/compile.txt"; exit 1; }
codesign -f -s - "$OUT/swallow.dylib" "$P/SwallowPrefs"
W=$(mktemp -d)
command -v xcodegen > /dev/null || brew install -q xcodegen > /dev/null
(cd tools/tests/sim && xcodegen -q)
xcodebuild build-for-testing -project tools/tests/sim/Touches.xcodeproj -scheme Touches -derivedDataPath "$W" \
  -destination "generic/platform=iOS Simulator" ARCHS=$(uname -m) > "$OUT/build.txt" 2>&1 & build=$!
xcrun simctl list runtimes | tee "$OUT/runtimes.txt"
ids=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
best={}
for r in json.load(sys.stdin)["runtimes"]:
    if r["isAvailable"] and r["platform"]=="iOS" and "-iPhone" not in r["identifier"]: best[r["version"].split(".")[0]]=r["identifier"]
ids=[best[k] for k in sorted(best,key=int,reverse=True)]; pick=sys.argv[1]
print(*(ids[int(pick):int(pick)+1] if pick else ids))' "$PICK")
for id in $ids; do
  tag="${id##*.}"; D="$OUT/$tag"; mkdir -p "$D"; : > "$D/log.txt"; echo "== $tag"
  dev=$(xcrun simctl create "swallow-$tag" "iPhone 16 Pro" "$id") || continue
  xcrun simctl boot "$dev"; xcrun simctl bootstatus "$dev" > /dev/null
  sim() { xcrun simctl spawn "$dev" "$@"; }
  say() { sim notifyutil -p "com.swallow.test.$1"; }
  sim launchctl setenv SWALLOW_LOG "$D/log.txt"
  sim launchctl setenv SWALLOW_PREFS "$P/SwallowPrefs"
  sim launchctl setenv DYLD_INSERT_LIBRARIES "$OUT/swallow.dylib"
  sim launchctl stop com.apple.SpringBoard; sleep 15
  sim launchctl unsetenv DYLD_INSERT_LIBRARIES
  say methods
  wait "$build"
  for app in Preferences mobilesafari mobileslideshow MobileAddressBook; do # the first start is slow, and the tests don't wait long
    xcrun simctl launch "$dev" com.apple.$app > /dev/null 2>&1; sleep 4
  done
  for app in Preferences mobilesafari mobileslideshow MobileAddressBook; do xcrun simctl terminate "$dev" com.apple.$app > /dev/null 2>&1; done
  xcrun simctl io "$dev" recordVideo --codec=h264 -f "$W/video.mp4" > /dev/null 2>&1 & rec=$!
  TEST_RUNNER_PICTURES="$D" xcodebuild test-without-building -project tools/tests/sim/Touches.xcodeproj -scheme Touches \
    -derivedDataPath "$W" -destination "id=$dev" -retry-tests-on-failure -test-iterations 2 ${ONLY:+-only-testing:Touches/Touches/$ONLY} > "$D/touches.txt" 2>&1; grep -E "error|passed|failed" "$D/touches.txt" | head
  sleep 1; kill -INT $rec; wait $rec
  ls -l "$W/video.mp4"
  for from in 0 240 480 720 960; do # in pieces, since GitHub takes nothing over 100 MB
    avconvert --preset Preset960x540 --start $from --duration 240 --source "$W/video.mp4" --output "$D/video$from.mp4" --replace > /dev/null 2>&1 || rm -f "$D/video$from.mp4"
  done; ls -l "$D"/video*.mp4
  sips -Z 900 "$D"/*.jpg > /dev/null
  cp ~/Library/Logs/DiagnosticReports/SpringBoard* "$D/" 2>/dev/null
  xcrun simctl shutdown "$dev"; xcrun simctl delete "$dev"
  cat "$D/log.txt" | grep -v -- '-\['
done
rm -rf "$OUT"/swallow.dylib* "$P"
exit 0