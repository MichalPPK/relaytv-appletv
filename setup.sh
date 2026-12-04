#!/bin/bash
# Makes the Xcode project and installs VLCKit. Run once on your Mac (and again after pulling a new version):
#   ./setup.sh
# Then open PRXRelayTV.xcworkspace (not the .xcodeproj).
set -e
cd "$(dirname "$0")"
if ! command -v xcodegen >/dev/null; then
  command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
  brew install xcodegen
fi
if ! command -v pod >/dev/null; then
  command -v brew >/dev/null || { echo "Install Homebrew first: https://brew.sh"; exit 1; }
  brew install cocoapods
fi
xcodegen generate
pod install --repo-update
echo
echo "Done. Opening PRXRelayTV.xcworkspace."
echo "Apple TV: scheme PRXRelayTV.  iPad: scheme PRXRelayPad (or ./make-ipa.sh for an .ipa to sideload)."
open PRXRelayTV.xcworkspace
