# Changelog

## 2.0.0 – App Store version, iPhone and Mac
- New: iPhone layout (tabs) and a native Mac app (menus, full screen, sandboxed). One bundle ID, `win.pawel.relaytv`, for all four devices.
- New: tip jar with three optional tips (StoreKit 2). Nothing is locked: every feature is free.
- New: multi-view, up to four channels (two on iPhone). Settings, Playback has a switch; on by default.
- New: twelve themes and seven accent colours, the same as on Android.
- New: built-in demo (Blender films under CC BY, Apple test streams), so the app can be tried and reviewed without a playlist.
- New: licences, credits and privacy pages in About.
- Fixed: changing channel in the player could reach a locked group without the PIN. Favourites and Recently watched also hide locked channels now when "Hide locked groups" is on. Groups lock again when the app is put away.
- Fixed: the place in a film is saved every 20 seconds and when the app is put away, not only when the player is closed.
- Fixed: catch-up uses the provider's reported time zone instead of always UTC (switch in Settings, Playback).
- Fixed: big movie categories are sorted once, not on every redraw. Posters and logos are kept between runs.
- Fixed: the Apple TV screen saver could start during playback. The iPad guide time shift buttons cancelled each other out. Logins were capitalised while typing on iPad.
- Security: logins, playlist addresses and the PIN moved to the Keychain. Saved favourites and lists no longer contain the Xtream login.
- Removed: the original start-up photo. Midnight signal is the default.
- The app installs next to 1.x (new bundle ID): add your playlists again.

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
