# Putting PRX RelayTV on the App Store

One app record covers Apple TV, iPhone, iPad and Mac. Do the steps in this order.

## 1. Before App Store Connect
1. Apple Developer Program membership ($99 USD a year). A free Apple ID cannot publish.
2. App Store Connect, Business: sign the **Paid Apps Agreement** and add bank and tax details. Without it, tips do not load, even in testing.
3. In `site/apple/`, replace `SUPPORT_EMAIL` in both pages with your support address. Upload the folder so these open:
   https://relaytv.pawel.win/apple/privacy.html and https://relaytv.pawel.win/apple/support.html
   Keep them free of links to the Bitcoin shop: App Review follows these links.
4. Put your team ID in `Config/Signing.xcconfig`. The bundle ID is `win.pawel.relaytv` and cannot change after the first upload.
5. developer.apple.com, Identifiers: register `win.pawel.relaytv` (explicit) with In-App Purchase on (it is by default).

## 2. The app record
App Store Connect, Apps, +, New App. Platforms: **iOS, macOS and tvOS**. Name `PRX RelayTV`, English (U.S.), bundle ID `win.pawel.relaytv`, SKU `relaytv-apple`.

| Field | Text |
|---|---|
| Subtitle (30) | Player for your IPTV playlist |
| Category | Entertainment; second: Photo & Video |
| Price | Free |
| Privacy policy | https://relaytv.pawel.win/apple/privacy.html |
| Support address | https://relaytv.pawel.win/apple/support.html |
| Copyright | 2026 Pawel Klimas (PolandRoX Inc.) |
| Licence agreement | Apple's standard one |

**Promotional text (170)**

Watch your own TV subscription on Apple TV, iPhone, iPad and Mac. Several playlists and guides together, multi-view and catch-up. Free, with no ads.

**Keywords (100)**

m3u,xtream,xmltv,epg,tv guide,playlist,live tv,catch up,multiview,m3u8,hls,vod,stream

**Description**

PRX RelayTV plays the TV subscription you already have, on every Apple screen you own.

It is a player only: it comes with no channels, films or subscriptions. Add the Xtream login or M3U address from your own provider, or look around with the built-in demo first.

PLAYLISTS AND GUIDES
• Add as many playlists as you like and use them together
• Add extra TV guides; each one fills the gaps the others leave
• Three-hour guide grid with details and catch-up replay

WATCHING
• Up to four channels at once with multi-view (two on iPhone)
• Movies and shows with resume, favourites and A to Z lists
• Subtitle and audio track choice
• Search across channels, movies and shows

MADE FOR EACH DEVICE
• Apple TV: built for the Siri Remote
• iPhone and iPad: touch gestures, Split View and keyboard shortcuts
• Mac: a real Mac app with menus and full screen

YOUR HOME, YOUR RULES
• Lock channel groups with a PIN, or hide them
• Twelve themes, seven accent colours and four start-up pictures
• No account, no ads, no tracking. Logins stay in your device's Keychain

Everything is free. If you enjoy it, there is an optional tip jar.

Use PRX RelayTV only with content you have the right to watch.

**What's new**: First release on the App Store.

## 3. The tips (In-App Purchases)
Monetization, In-App Purchases, +. Type **Consumable** for all three. Product IDs must match exactly.

| Reference name | Product ID | Price | Display name | Description |
|---|---|---|---|---|
| Tip small | win.pawel.relaytv.tip.small | $1.99 | Coffee tip | A small thank you |
| Tip medium | win.pawel.relaytv.tip.medium | $4.99 | Popcorn tip | Helps with upkeep |
| Tip large | win.pawel.relaytv.tip.large | $9.99 | Movie night tip | A big thank you |

Each needs a review screenshot: run the app from Xcode (its scheme uses the test store in `Config/PRXRelayTV.storekit`), open Settings, Tip jar, and take a picture. The same picture works for all three.
The first time, attach the three tips to the version under "In-App Purchases and Subscriptions" before you submit it. Prices in the app come from Apple, in the buyer's currency.

## 4. Questionnaires
- **App Privacy**: Data Not Collected.
- **Age rating**: answer for the app itself, which has no content. Unrestricted web access: No. User-generated content: No. Messaging: No. Advertising: No. Parental controls: Yes. Because people can add any stream, choosing a higher rating (16+ or 18+) with the override is the safer choice.
- **Export compliance**: the app only uses the encryption in Apple's system, already declared in the app (`ITSAppUsesNonExemptEncryption` = No).
- **Content rights**: the app contains third-party content (the CC BY demo) and you have the rights to it: Yes.
- **EU trader status** (Digital Services Act): needed to sell in the EU; tips count.

## 5. Screenshots
`tools/screenshots.sh iphone`, `ipad` and `tv` take them in the simulators with the demo, in the sizes Apple asks for (or download **App-Store-screenshots** from the GitHub run). For the Mac, open the app with the demo, size the window as you like, press ⇧⌘4 then Space, and bring the picture to 2880 x 1800 or 1440 x 900 (16:10).
Do not use pictures with real channels or logos: that is the most common reason players like this are refused.

## 6. Upload
```
./setup.sh
./make-appstore.sh
```
Then in App Store Connect choose the build for each platform. Test with TestFlight first: go through TESTING.md on a real Apple TV, iPhone, iPad and Mac.
Every later upload needs a higher `CURRENT_PROJECT_VERSION` in `project.yml`.
From April 2027 Apple requires Xcode 27.

## 7. Notes for App Review
Paste this into the review notes. No sign-in is needed.

> PRX RelayTV is a media player for the user's own TV playlist (M3U or Xtream) and XMLTV guide. It contains no channels, does not link to or recommend any provider, and sells no content.
>
> To test everything without a playlist: open the app and choose "Look around with the demo". The demo has six channels, a guide, two films and a short series. The films are by the Blender Foundation under Creative Commons Attribution, and the test channels are Apple's public HLS examples.
>
> In-App Purchases are optional tips under Settings, Tip jar. They unlock nothing.
>
> NSAllowsArbitraryLoads: users enter their own server addresses and many providers only offer http, so exceptions cannot be listed in advance.
>
> Playback uses VLCKit (LGPL 2.1), unmodified, as a separate dynamic framework. The licence is under Settings, About.

## If it is refused
- **5.2.3 / 5.2.2 (third-party content)**: reply that the app is a player with no content, point to the demo, and check no screenshot shows a real channel.
- **4.3 (similar apps)**: point to what is different: guides that fill each other's gaps, multi-view, one free app for four devices with native screens.
- **3.1.1**: nothing in the app may mention the Bitcoin codes. It does not.
