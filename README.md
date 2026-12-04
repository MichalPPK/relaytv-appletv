# PRX RelayTV for Apple TV and iPad

The regular PRX RelayTV (not Plus) as native Apple apps: SwiftUI, with VLCKit as the player. Free: no licence code, nothing locked.
One Xcode project, two apps sharing `Sources/Shared` (playlists, guides, player, settings):
- **PRXRelayTV**: Apple TV (tvOS 17+), Siri Remote. Screens in `Sources/TV`.
- **PRXRelayPad**: iPad (iPadOS 17+), touch and hardware keyboard. Screens in `Sources/iPad`.

## iPad: make an .ipa to sideload

```
./setup.sh        # once
./make-ipa.sh     # -> build/PRX-RelayTV-iPad-1.1.0.ipa (unsigned)
```

Install the .ipa with Sideloadly or AltStore: they sign it with your Apple ID (free IDs: re-sign every 7 days).
Or run it straight from Xcode: scheme **PRXRelayPad**, your iPad as destination, your team under Signing & Capabilities.

### iPad controls
- Sidebar: Live TV, Guide, Movies, Shows, Search, Settings (⌘1–⌘6; ⌘R reloads playlists). Hide it for more room.
- Live TV: tap a channel to watch; swipe left on it for favourite or catch-up; type in the filter box. Wide windows show groups beside the channels; narrow ones (portrait, Split View) use the Groups button.
- Guide: fitted to the window (3 hours wide, 2 in narrow windows). Tap a programme on now to watch, others for details and Replay. Swipe sideways or ⌘← / ⌘→ for earlier and later, ⌘0 for now.
- Movies and shows: categories beside a poster grid, filter box, press and hold a poster for favourite or play.
- Player, touch: tap for controls; double-tap left or right side for −10 s / +30 s; on live TV swipe up or down to change channel. Top bar: subtitle and audio track menus, favourite. Time bar to scrub.
- Player, keyboard: Space play/pause, ← → skip (live: info), ↑ ↓ change channel, S subtitles, A audio track, F favourite, I info, Esc close.
- Sound plays with the silent switch on. The screen does not dim while playing.

## Build (Apple TV)

Needs a Mac with Xcode 16 or newer and Homebrew. Apple TV with tvOS 17 or newer.

```
cd relay-appletv
./setup.sh
```

`setup.sh` installs XcodeGen and CocoaPods if they are missing, makes `PRXRelayTV.xcodeproj` from `project.yml`, installs
TVVLCKit and opens **PRXRelayTV.xcworkspace**. Always open the .xcworkspace, not the .xcodeproj.

In Xcode:
1. Select the PRXRelayTV target, Signing & Capabilities, and pick your team (a free Apple ID works for your own Apple TV; the app then expires after 7 days).
2. Pair the Apple TV: Window, Devices and Simulators (Apple TV: Settings, Remotes and Devices, Remote App and Devices).
3. Choose the Apple TV as the run destination and press Run.

Tests: Product, Test (⌘U) runs the playlist, guide and address tests in `Tests/`.

If you change files or add new ones, run `xcodegen generate && pod install` again (or `./setup.sh`).

## What it does

- **Several playlists at once**: Xtream logins and M3U addresses, each on or off. Live TV lists the groups under each playlist's name.
- **Several TV guides**: each playlist's own guide (Xtream xmltv.php, M3U url-tvg) plus any number of extra XMLTV guides (.xml or .xml.gz).
  Guides are used in order; a later one only fills the channels and times earlier ones leave empty. Matching by guide id, then by channel name
  ("UK: Northline News HD" finds "Northline News"). Kept 12 hours, then downloaded again. Time shift for guides in the wrong time zone.
- **Live TV**: groups, favourites, recently watched, now-playing line with progress. Full-screen player: Up/Down change channel,
  Select shows the info bar then the menu (subtitles, audio track, favourite), Menu goes back. Retries twice when a stream drops.
- **Guide**: three-hour grid, earlier/later, group filter. Select a programme on now to watch, a past one to replay (catch-up), a later one for details.
- **Catch-up**: Xtream timeshift and M3U catchup (default, append, shift, flussonic). Press and hold a channel, Catch-up.
- **Movies and shows** (Xtream): categories, A to Z, posters, details, resume, favourites, continue watching, seasons and episodes.
- **Search**: channels, movies and shows.
- **Parental lock**: PIN, locked groups (or hidden), asked once per run.
- **Subtitles**: on by default if chosen; picks the preferred language, else the first track, without switching off and on.
- **Start-up picture**: the original or four built-in pictures (free here).

## Not in this first version
Multi-view, recordings, Stremio, backups, phone QR entry, theme choice, Plus features. Recordings are limited on tvOS (no background work).

## Notes
- tvOS keeps app data only in UserDefaults (settings, playlists, favourites, positions); playlists and guides are cached in Caches, which tvOS may clear.
- Plain http is allowed (`NSAllowsArbitraryLoads`), since most providers use it. App Store review may ask why; for sideloading it does not matter.
- Live format (Settings, Playback): MPEG-TS by default. Switch to HLS if a provider's channels do not start.
- Very large guides (hundreds of MB) take a while on the first load; only 7 days back and 4 days ahead are kept in memory.

## Building on GitHub (no Mac needed)
Push this folder to a GitHub repository. `.github/workflows/ipad-ipa.yml` builds the unsigned iPad .ipa on a GitHub-hosted Mac
for every push (or Actions, Build iPad IPA, Run workflow). When the run is green, download **PRX-RelayTV-iPad** from its
Artifacts section, unzip it, and install the .ipa with Sideloadly or AltStore.
