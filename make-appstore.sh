#!/bin/bash
# Archives the apps for the App Store and uploads them to App Store Connect.
#   ./make-appstore.sh             all three: Apple TV, iPhone/iPad, Mac
#   ./make-appstore.sh tv mobile   only those (tv, mobile, mac)
#   ./make-appstore.sh --no-upload makes the signed files in build/appstore/ without uploading
# First: ./setup.sh, your team in Config/Signing.xcconfig, your Apple ID in Xcode > Settings > Accounts, and the app
# record in App Store Connect (see APPSTORE.md). Each upload needs a new CURRENT_PROJECT_VERSION in project.yml.
set -eo pipefail
cd "$(dirname "$0")"
[ -d PRXRelayTV.xcworkspace ] || { echo "Run ./setup.sh first."; exit 1; }
TEAM=$(sed -nE 's/^DEVELOPMENT_TEAM *= *([A-Z0-9]{10}).*/\1/p' Config/Signing.xcconfig)
[ -n "$TEAM" ] || { echo "Put your ten-character team ID in Config/Signing.xcconfig first."; exit 1; }
DEST=upload; WHICH=()
for a in "$@"; do case "$a" in --no-upload) DEST=export;; tv|mobile|mac) WHICH+=("$a");; *) echo "Unknown: $a"; exit 1;; esac; done
[ ${#WHICH[@]} -gt 0 ] || WHICH=(tv mobile mac)
mkdir -p build/appstore
cat > build/appstore/options.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$DEST</string>
<key>teamID</key><string>$TEAM</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
</dict></plist>
P
for w in "${WHICH[@]}"; do
  case $w in
    tv) S=PRXRelayTV; D='generic/platform=tvOS';;
    mobile) S=PRXRelayMobile; D='generic/platform=iOS';;
    mac) S=PRXRelayMac; D='generic/platform=macOS';;
  esac
  echo "== $S: archiving"
  xcodebuild -workspace PRXRelayTV.xcworkspace -scheme $S -configuration Release -destination "$D" \
    -archivePath build/appstore/$S.xcarchive -allowProvisioningUpdates archive | grep -E "error:|ARCHIVE"
  echo "== $S: $DEST"
  xcodebuild -exportArchive -archivePath build/appstore/$S.xcarchive -exportPath build/appstore/$S \
    -exportOptionsPlist build/appstore/options.plist -allowProvisioningUpdates | grep -E "error:|EXPORT|Upload"
done
echo "Finished. Uploaded builds appear in App Store Connect under TestFlight after a few minutes."
