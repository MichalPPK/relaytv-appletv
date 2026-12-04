# Testing PRX RelayTV for Apple TV

## Unit tests
⌘U in Xcode: M3U parsing and catch-up addresses, Xtream addresses, XMLTV times, a .gz guide, guide matching and gap filling, sorting.

## On the Apple TV
1. First start: splash, then Welcome. Add an Xtream login (wrong password shows "Wrong username or password"), then an M3U playlist.
2. Live TV: both playlists appear as sections in the group list; All channels lists both. Select a channel: it plays within a few seconds.
3. Player: Up/Down change channel; Select shows the info bar (now/next), Select again opens the menu; Menu closes the player. Pull the network: it retries, then shows the error; Select retries.
4. Guides: Settings, TV guides shows each playlist's own guide; add an extra guide (.xml.gz). Status lists programme counts. Channels without the first guide get programmes from the second.
5. Guide tab: grid fills, Earlier/Later move three hours, the group button filters. Select a programme on now: plays. A past one on a catch-up channel: details with Replay.
6. Catch-up: press and hold a channel with the clock icon, Catch-up, pick yesterday's programme.
7. Movies: categories load, posters show, A to Z on/off in Appearance. Play, go back after a few minutes: Resume appears. Favourite, then Favourites list. Shows: seasons and episodes.
8. Search: type a channel and a movie name; both sections fill.
9. Parental lock: set PIN, lock a group: opening it asks once. Hide locked groups hides it. Remove PIN.
10. Subtitles on by default with a preferred language: a movie with subtitle tracks shows them without toggling.
11. Restart the app: playlists, guides, favourites and the start-up picture are kept.

## iPad (1.1.0)
1. `./make-ipa.sh` finishes with "Made build/PRX-RelayTV-iPad-1.1.0.ipa"; Sideloadly installs it; the icon and launch colour show.
2. Landscape: sidebar, groups beside channels. Portrait and Split View: Groups button instead. Rotating keeps the section.
3. Live TV: tap plays; swipe left gives Favourite and (catch-up channels) Catch-up; filter box narrows the list.
4. Player: tap toggles controls; they hide after 4 s while playing. Double-tap right side +30 s on a movie. Swipe up on live TV changes channel. Subtitle menu lists tracks and Off; audio menu lists tracks. Time bar scrubs.
5. Keyboard (Magic Keyboard or Bluetooth): ⌘1–⌘6 switch sections; in the player Space, ← →, ↑ ↓, S, A, F, I, Esc all work.
6. Guide: grid fits the width, ⌘← ⌘→ and sideways swipes page, tapping a past catch-up programme offers Replay.
7. Movies: grid, details sheet with Resume after watching a few minutes; Continue watching lists it.
8. Silent switch on: sound still plays. Screen does not lock during playback.
