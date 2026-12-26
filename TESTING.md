# Testing PRX RelayTV 2.0.0

Unit tests: scheme PRXRelayMobile, ⌘U (playlists, guides, catch-up times, lock, Keychain, demo, tips).

## On each device: Apple TV, iPhone, iPad, Mac
1. First start: start-up picture, then Welcome. "Look around with the demo" shows six channels, a guide, two films and a series. **Play every demo item once**: App Review will.
2. Add an Xtream login (a wrong password says so), then an M3U playlist. Both show in Live TV. Restart: they are still there.
3. Two guides: Settings, TV guides lists programme counts; channels missing from the first get the second.
4. Player: change channel, pause, subtitles, audio track. Leave the app during live TV and come back: it starts again.
5. Film: watch two minutes, leave the app from the player, force-quit it, reopen: Resume is offered.
6. Catch-up starts at the right programme. If hours out, the time zone switch in Playback fixes it.
7. Lock a group. From an open channel, change channel through the list: the locked ones are skipped. Put the app away and return: the PIN is asked again. With "Hide locked groups", they are also gone from Favourites and Recently watched.
8. Multi-view: two, three, four pictures; sound follows the chosen one; Full screen, Change, Remove. Switch it off in Playback: its buttons disappear.
9. Themes and accents change at once and survive a restart.
10. Tip jar (run from Xcode): three tips with prices; buying shows a thank-you. Again in TestFlight, where it is free.
11. About: privacy, licences and LGPL pages open and scroll (on Apple TV with the remote).

## Also
- iPhone: portrait and landscape, small and large sizes. iPad: Split View and keyboard shortcuts.
- Mac: menus, full screen, closing the window quits, the screen stays on during playback.
- Apple TV: the screen saver does not start during playback.
