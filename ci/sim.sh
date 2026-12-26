# tries the app in the simulator; started by the build with a time limit
T() { perl -e "alarm shift; exec @ARGV" "$@"; }; say() { echo "[$(date +%T)] $*"; }
ID=$(xcrun simctl list devices available | grep -E "iPhone 1[5-7]" | head -1 | grep -oE "[0-9A-F-]{36}")
say boot "$ID"; xcrun simctl list devices | grep "$ID"; T 120 xcrun simctl boot "$ID" || true; T 400 xcrun simctl bootstatus "$ID" -b | tail -2 || true; say booted
APP=$(find sim/Build/Products -name Fahrspur.app -maxdepth 2 | head -1)
codesign -s - -f "$APP" || true
for i in 1 2 3; do T 200 xcrun simctl install "$ID" "$APP" && break; say again; sleep 10; done; say installed
mkdir -p shots; T 60 xcrun simctl privacy "$ID" grant location app.fahrspur.nav || true
SIMCTL_CHILD_FS_OUT="$PWD/shots" SIMCTL_CHILD_FS_PIC="$PWD/ci/road.png" SIMCTL_CHILD_FS_JS="$PWD/ci/test.js" T 120 xcrun simctl launch --stderr="$PWD/shots/err.txt" "$ID" app.fahrspur.nav
say launched; sleep 25; T 60 xcrun simctl io "$ID" screenshot shots/home.png || true
for i in $(seq 1 110); do test -f shots/page.txt && break; [ $((i%6)) = 3 ] && [ $i -lt 70 ] && perl -e "alarm 25; exec @ARGV" xcrun simctl io "$ID" screenshot shots/t$((10+i)).png >/dev/null 2>&1 || true; [ $((i%4)) = 0 ] && { T 30 xcrun simctl spawn "$ID" launchctl list > ll.txt && ! grep -q fahrspur ll.txt && break; }; sleep 5; done; say page; ls -la shots; sleep 2
cp "$(T 60 xcrun simctl get_app_container "$ID" app.fahrspur.nav data)/Documents/log/log.txt" shots/log.txt || true
for i in $(seq 1 90); do test -f shots/ready.txt && break; sleep 3; done
xcrun simctl io "$ID" recordVideo --codec h264 --force shots/practice.mp4 >/dev/null 2>&1 & V=$!
sleep 4; touch shots/go.txt; sleep 24; perl -e "alarm 60; exec @ARGV" xcrun simctl io "$ID" screenshot shots/drive.png || true
sleep 30; kill -INT $V; for i in 1 2 3 4 5 6 7 8; do kill -0 $V 2>/dev/null || break; sleep 1; done
if [ "$(stat -f %z shots/practice.mp4 2>/dev/null || echo 0)" -gt 60000000 ]; then T 150 avconvert --source shots/practice.mp4 --output shots/small.mp4 --preset PresetHighestQuality --replace >/dev/null 2>&1; rm -f shots/practice.mp4; [ -f shots/small.mp4 ] && [ "$(stat -f %z shots/small.mp4)" -lt 90000000 ] && mv shots/small.mp4 shots/practice.mp4 || rm -f shots/small.mp4; fi
cp "$(T 60 xcrun simctl get_app_container "$ID" app.fahrspur.nav data)/Documents/log/log.txt" shots/log.txt || true
find ~/Library/Logs/DiagnosticReports -name "Fahrspur*" -print | head -1 | while read f; do echo "=== CRASH"; python3 ci/crash.py "$f"; done
echo "=== LOG"; tail -c 6000 shots/log.txt; echo
echo "=== ERR"; head -c 3000 shots/err.txt; echo
echo "=== EYES"; cat shots/eyes.txt; echo; echo "=== SPEECH"; cat shots/speech.txt; echo; echo "=== PAGE"; cat shots/page.txt; echo
T 60 xcrun simctl spawn "$ID" launchctl list | grep -i fahrspur || echo "APP NOT RUNNING"
