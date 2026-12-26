#!/bin/bash
# Makes the Xcode project and installs VLCKit. Run once on your Mac, and again after changing project.yml or adding files:
#   ./setup.sh
# Then open PRXRelayTV.xcworkspace (not the .xcodeproj).
set -e
cd "$(dirname "$0")"
need() { command -v "$1" >/dev/null && return; command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }; brew install "$2"; }
need xcodegen xcodegen
need pod cocoapods
xcodegen generate
pod install --repo-update
echo
echo "Done. Schemes: PRXRelayTV (Apple TV), PRXRelayMobile (iPhone and iPad), PRXRelayMac (Mac)."
echo "App Store: ./make-appstore.sh.  Sideloading an iPhone or iPad: ./make-ipa.sh."
[ "$1" = "--no-open" ] || open PRXRelayTV.xcworkspace
