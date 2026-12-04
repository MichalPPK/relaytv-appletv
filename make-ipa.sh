#!/bin/bash
# Builds the iPad app and packs it as an unsigned .ipa for Sideloadly, AltStore or similar, which sign it with your Apple ID.
#   ./make-ipa.sh            -> build/PRX-RelayTV-iPad-<version>.ipa
# Run ./setup.sh once first.
set -e
cd "$(dirname "$0")"
[ -d PRXRelayTV.xcworkspace ] || { echo "Run ./setup.sh first."; exit 1; }
rm -rf build/ipa build/dd
xcodebuild -workspace PRXRelayTV.xcworkspace -scheme PRXRelayPad -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build/dd \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build | tail -n 20
APP=$(find build/dd/Build/Products/Release-iphoneos -maxdepth 1 -name "*.app" | head -n 1)
[ -n "$APP" ] || { echo "Build failed: no .app found."; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Info.plist")
mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
OUT="build/PRX-RelayTV-iPad-$VERSION.ipa"
rm -f "$OUT"
(cd build/ipa && zip -qry "../$(basename "$OUT")" Payload)
rm -rf build/ipa
echo
echo "Made $OUT"
echo "Drag it into Sideloadly (or AltStore) with the iPad connected, sign in with your Apple ID, and install."
