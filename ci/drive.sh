T() { perl -e "alarm shift; exec @ARGV" "$@"; }; say() { echo "[$(date +%T)] $*"; }
ID=$(xcrun simctl list devices available | grep -E "iPhone 1[5-7]" | head -1 | grep -oE "[0-9A-F-]{36}")
say boot "$ID"; xcrun simctl list devices | grep "$ID"; T 120 xcrun simctl boot "$ID" || true; T 400 xcrun simctl bootstatus "$ID" -b | tail -1 || true
APP=$(find sim/Build/Products -name Fahrspur.app -maxdepth 2 | head -1); W=$(find "$APP" -name map4.js | head -1); say "$W"; for f in index.html map4.js signs.png; do cp Fahrspur/web/$f "$(dirname "$W")/$f"; done
codesign -f -s - "$APP" || true; for i in 1 2 3; do T 200 xcrun simctl install "$ID" "$APP" && break; sleep 10; done; say installed
mkdir -p shots; T 60 xcrun simctl privacy "$ID" grant location app.fahrspur.nav || true; T 60 xcrun simctl location "$ID" set 50.0881,9.0641 || true
xcrun simctl io "$ID" recordVideo --codec h264 --force shots/drive.mp4 >/dev/null 2>&1 & V=$!
SIMCTL_CHILD_FS_OUT="$PWD/shots" SIMCTL_CHILD_FS_PIC="$PWD/ci/road.png" SIMCTL_CHILD_FS_JS="$PWD/ci/drive.js" T 120 xcrun simctl launch --stderr="$PWD/shots/err.txt" "$ID" app.fahrspur.nav; say launched
for i in $(seq 1 100); do test -f shots/ready.txt && break; sleep 2; done; say ready
for i in $(seq 1 90); do test -f shots/page.txt && break; sleep 4; done; say page; kill -INT $V; for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 $V 2>/dev/null || break; sleep 1; done
cp "$(T 60 xcrun simctl get_app_container "$ID" app.fahrspur.nav data)/Documents/log/log.txt" shots/log.txt || true; cat shots/page.txt | cut -c1-3000; ls -la shots
