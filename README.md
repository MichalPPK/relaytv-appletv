# PRX RelayTV for Apple TV, iPhone, iPad and Mac

The regular PRX RelayTV as native Apple apps: SwiftUI, with VLCKit as the player. Free, with an optional tip jar. Nothing is locked.

| Scheme | Device | Own screens |
|---|---|---|
| PRXRelayTV | Apple TV, tvOS 17+ | `Sources/TV` |
| PRXRelayMobile | iPhone and iPad, iOS 17+ | `Sources/Touch`, `Sources/Phone` |
| PRXRelayMac | Mac, macOS 14+ | `Sources/Touch`, `Sources/Mac` |

`Sources/Shared` holds everything else: playlists, guides, player, tips, settings.

## Build
Needs a Mac with Xcode 26 or newer and Homebrew.
1. Put your team ID in `Config/Signing.xcconfig` (or pick the team in Xcode).
2. `./setup.sh`, which opens **PRXRelayTV.xcworkspace**. Always open the workspace, not the .xcodeproj.
3. Choose a scheme and a device, press Run. Tests: scheme PRXRelayMobile, ⌘U (use an iOS 26.2 simulator: Apple's test store is broken on 26.5).

| Script | What it does |
|---|---|
| `setup.sh` | Makes the Xcode project, installs VLCKit |
| `make-appstore.sh` | Archives and uploads to App Store Connect |
| `make-ipa.sh` | Unsigned .ipa for Sideloadly or AltStore |
| `tools/screenshots.sh` | App Store pictures from the simulators |
| `tools/make_art.py` | Draws the demo artwork and Mac icon |

**App Store:** follow `APPSTORE.md`. **Tips:** `Config/PRXRelayTV.storekit` is a local test store, used when you run from Xcode.
**Web pages** for the privacy policy and help are in `site/apple/`.

GitHub builds all three apps, runs the tests and takes the pictures on every push (`.github/workflows/build.yml`).

## Features
Several Xtream and M3U playlists at once; several XMLTV guides that fill each other's gaps; live TV with favourites and recent; guide grid; catch-up; movies and shows with resume; multi-view; search; parental PIN; twelve themes; four start-up pictures; demo.

Not included: recordings, Stremio, backups, Plus features.

## Controls
- **Apple TV:** Up/Down change channel, Select shows the info bar and then the menu, Menu goes back. Hold a channel for favourite, catch-up and multi-view.
- **iPhone and iPad:** tap for controls, double-tap a side to skip, swipe up or down to change channel. iPad keyboard: ⌘1–⌘6, ⌘R.
- **Mac:** move the pointer for controls, double-click for full screen, ⌘1–⌘6, ⌘R.
- **Player keys (iPad and Mac):** Space, arrows, S subtitles, A audio, F favourite, I info, Esc close.

## Notes
- Logins are in the Keychain. Playlists and guides are cached and can be cleared by the system; they are downloaded again.
- VLCKit is LGPL 2.1, unmodified, in its own framework.
