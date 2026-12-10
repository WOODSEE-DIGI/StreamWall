# StreamWall

A simple live stream viewer for monitoring 3 live stream feeds. Twitch landscape & Youtube in both Landscape & Vertical. Super easy to set up and then you always know what your audience is seeing live.

| | Left column | Right column |
|---|---|---|
| **Top** | Twitch landscape (16:9) | YouTube vertical (9:16) |
| **Bottom** | YouTube landscape (16:9) | *same pane, full height* |

The app is a small SwiftUI shell around a shared HTML dashboard (`Resources/Dashboard`). The dashboard uses the official Twitch and YouTube player embeds, so no stream keys or API tokens are stored in the app.

By default StreamWall launches into the **top half of the portrait display** and never covers the whole monitor. Settings ▸ Behaviour lets you switch between top half, bottom half, full screen (opt-in only), or keeping the last window position.

## Download

A signed disk image is included in the repository: [`Releases/StreamWall-1.0.0.dmg`](Releases/StreamWall-1.0.0.dmg). Download it, open it, and drag `StreamWall.app` to Applications. It is Developer ID signed with Hardened Runtime but not notarized; if macOS quarantines it after transfer, run `xattr -d com.apple.quarantine /Applications/StreamWall.app`.

## Screenshots

Settings and channel configuration:

![StreamWall settings](Screenshots/Screenshot%202026-12-07%20at%202.29.46%E2%80%AFpm.png)

YouTube Studio before the encoder connects (the key names only — no key values are shown):

![YouTube Studio awaiting encoder](Screenshots/Screenshot%202026-12-07%20at%202.32.35%E2%80%AFpm.png)

**Enable the vertical encoder in YouTube Studio before you start streaming.** Once the stream is running, right-click **both** live windows — the landscape one and the vertical one — and choose **Copy embed code** to obtain the two Feed URLs:

![Copy embed code from the live window](Screenshots/Screenshot%202026-12-07%20at%202.36.30%E2%80%AFpm.png)

The three-pane dashboard in light mode with a live stream:

![StreamWall dashboard in light mode](Screenshots/Screenshot%202026-12-07%20at%202.37.24%E2%80%AFpm.png)

The dashboard in dark mode:

![StreamWall dashboard in dark mode](Screenshots/Screenshot%202026-12-07%20at%202.38.35%E2%80%AFpm%20%283%29.png)

Designed for half height of portrait monitors:

![Dashboard and Twitch stream manager](Screenshots/Screenshot%202026-12-07%20at%202.42.10%E2%80%AFpm%20%283%29.png)

## Build

```bash
cd /path/to/StreamWall
xcodegen generate
open StreamWall.xcodeproj
```

Xcode 27+ / Swift 6 language mode, macOS 14+ deployment target. Hardened Runtime is on; the only entitlement is `com.apple.security.network.client` (outbound access to Twitch/YouTube plus the loopback dashboard server).

### Building with your own Apple account

The project does not hardcode a signing team. Supply your own Team ID before generating the project:

```bash
export STREAMWALL_DEVELOPMENT_TEAM=YOURTEAMID
xcodegen generate
```

Then select your team under **Signing & Capabilities** in Xcode if prompted. The channel, Twitch name, YouTube handle/ID and feed URLs in Settings are examples — replace them with your own. No stream keys or API tokens belong in this repository.

## Run

1. Build and run the `StreamWall` scheme.
2. On launch the window moves to the portrait display (1200 × 1920) and enters Full Screen. Turn this off in **StreamWall → Settings… → Behaviour** if you prefer to place it yourself.
3. Hover a pane and click **⟳** to refresh only that feed, or **↗** to open that channel in your normal browser.
4. Use **Twitch sign-in** in the footer to open a pop-out sign-in window. Login links inside the Twitch panes open the same pop-out. Closing it reloads both Twitch panes with the new session.

The footer also has **Reload all**, **Twitch dashboard** and **YouTube Studio** shortcuts.

Use **Settings… → Behaviour → Appearance** to choose **System**, **Light** or **Dark** dashboard chrome. Light mode makes the StreamWall frame clearly separate from the video content, which is useful when taking screenshots.

### Vertical feeds

- **Twitch Dual Format** is one broadcast and one stream key. When Twitch receives the landscape feed it also pushes the 9:16 rendition for mobile viewers, so there is no separate vertical URL to monitor — the layout has a single Twitch landscape pane only.
- **YouTube dual format** uses a main key plus a separate **vertical stream key**. The 16:9 main broadcast is auto-discovered from the channel's public `/live` page on launch and every 60 seconds (`ytInitialPlayerResponse.videoDetails` with `isLiveContent`), so restarts are followed automatically. The companion 9:16 vertical broadcast only exists if the **vertical encoder is enabled in YouTube Studio before streaming starts**, and it is unlisted so it never appears in a public channel feed. Once the stream is running, right-click **both** live windows (landscape and vertical) and choose **Copy embed code**; put the landscape URL in `youtubeLandscapeOverride` and the vertical URL in `youtubePortraitOverride`. Never put stream keys in StreamWall. If Studio shows **No data** while OBS reports two live connections, the keys in OBS and Studio have diverged — refresh the keys in Studio and update the encoder.

### Stream diagnosis

If a Twitch pane shows an error or blank video while YouTube is live, check what Twitch is actually serving: `yt-dlp -F https://www.twitch.tv/woodseeart`. If it lists only `audio_only`, the OBS/Aitum Twitch output is missing video. When all panes show **OFFLINE**, no platform is receiving a live stream right now.

## Feeds and the Aitum dual-format setup

The Twitch pane uses `woodseeart`; the YouTube panes use the channel's two public live videos (`@Swift-Maestro`, channel ID `UCFji-npjTficSNg6BeqAM-g`). Twitch Dual Format serves one broadcast in both orientations, while YouTube publishes separate 16:9 and 9:16 videos for its main and vertical ingest keys, so each YouTube pane has its own embed URL.

If a pane does not resolve to the right stream, paste the exact player URL into the matching **Feed URL** field in Settings. Each pane can be overridden independently; blank falls back to automatic channel detection.

## Standalone dashboard (no app build)

The HTML core works on its own in Chrome:

```bash
./Scripts/serve-dashboard.sh
```

This serves `Resources/Dashboard` on `http://127.0.0.1:8765` and opens Chrome. Use Chrome's Full Screen on the BenQ240. Edit `Resources/Dashboard/config.js` to change defaults.

## Project layout

- `Sources/FeedSettings.swift` — persisted configuration
- `Sources/LocalDashboardServer.swift` — loopback-only HTTP server (Twitch embeds need a real `parent` origin)
- `Sources/DashboardWebView.swift` — dashboard WKWebView bridge and native messaging
- `Sources/TwitchPane.swift` — first-party Twitch WebView overlaid on the landscape Twitch mount
- `Sources/DashboardView.swift` — dashboard host and portrait-display placement
- `Sources/SettingsView.swift` — settings scene
- `Resources/Dashboard/` — shared HTML/CSS/JS dashboard
- `Resources/AppIcon.svg` — editable icon source; `AppIcon.iconset/` and `AppIcon.icns` are the generated app icon assets
- `Tests/StreamWallTests/` — Swift Testing unit tests

## Licence

PolyForm Noncommercial 1.0.0 — see `LICENSE`.
