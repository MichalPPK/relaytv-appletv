#!/bin/bash
# Takes the App Store pictures in the simulators, with the built-in demo, into build/screenshots/. Run ./setup.sh first.
#   tools/screenshots.sh iphone | ipad | tv        one device
set -eo pipefail
cd "$(dirname "$0")/.."
case "$1" in
  iphone) SCHEME=PRXRelayMobile; DEV="iPhone 17 Pro Max"; SDK=iphonesimulator; SHOTS="live player guide movies movie multi themes";;
  ipad) SCHEME=PRXRelayMobile; DEV="iPad Pro 13-inch (M5)"; SDK=iphonesimulator; SHOTS="live player guide movies multi themes";;
  tv) SCHEME=PRXRelayTV; DEV="Apple TV 4K (3rd generation)"; SDK=appletvsimulator; SHOTS="live player guide movies multi themes";;
  *) sed -n 2,4p "$0"; exit 1;;
esac
ID=$(xcrun simctl list devices available | grep -F "$DEV (" | tail -1 | grep -oE '[0-9A-F-]{36}')
[ -n "$ID" ] || { echo "No simulator called $DEV. Add it in Xcode, or change the name here."; exit 1; }
xcodebuild -workspace PRXRelayTV.xcworkspace -scheme $SCHEME -configuration Debug -destination "id=$ID" -derivedDataPath build/shots-dd CODE_SIGNING_ALLOWED=NO build | grep -E "error:|BUILD"
APP=$(find build/shots-dd/Build/Products/Debug-$SDK -maxdepth 1 -name "*.app" | head -1)
xcrun simctl boot "$ID" 2>/dev/null || true
xcrun simctl bootstatus "$ID" >/dev/null
[ "$1" = tv ] || xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3
xcrun simctl install "$ID" "$APP"
mkdir -p build/screenshots/$1
N=1
for s in $SHOTS; do
  xcrun simctl terminate "$ID" win.pawel.relaytv 2>/dev/null || true
  xcrun simctl launch "$ID" win.pawel.relaytv -shot $s >/dev/null
  case $s in player|multi) sleep 25;; *) sleep 9;; esac
  xcrun simctl io "$ID" screenshot "build/screenshots/$1/$N-$s.png" >/dev/null 2>&1
  N=$((N + 1))
done
ls build/screenshots/$1
