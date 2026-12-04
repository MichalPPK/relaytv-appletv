# Changelog

## 1.1.0 – iPad
- New app in the same project: PRXRelayPad (iPad only, iPadOS 17+), with MobileVLCKit. Same playlists, guides, catch-up, movies and shows, search, parental lock and settings as the Apple TV app.
- Touch: sidebar navigation, swipe actions on channels, a guide grid fitted to the window, poster grid, player controls with time bar, double-tap to skip, swipe to change channel, subtitle and audio menus.
- Hardware keyboard: ⌘1–⌘6 sections, ⌘R reload, ⌘← ⌘→ ⌘0 in the guide; in the player Space, arrows, S, A, F, I, Esc.
- `make-ipa.sh` builds an unsigned .ipa for Sideloadly or AltStore.
- Code split into Sources/Shared, Sources/TV and Sources/iPad; asset catalogs split the same way.

## 1.0.0 – First Apple TV version
- SwiftUI tvOS app (tvOS 17+) with VLCKit (TVVLCKit 3.6) for playback. Built with XcodeGen and CocoaPods (`./setup.sh`).
- Several playlists (Xtream and M3U) and several TV guides, used together.
- Live TV, guide grid, catch-up, movies and shows (Xtream), search, favourites, recently watched, resume, parental PIN.
- Subtitles on by default (optional) pick a track by themselves.
- Free: no licence code.
