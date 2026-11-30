# TypeBar

Your [Monkeytype](https://monkeytype.com) stats, right in the macOS menu bar.

```
🔥12 ⌨️98
```

TypeBar shows your current streak and your personal best in the menu bar. Click it to open a panel with more stats.

## Features

- **Menu bar**: current streak 🔥 and personal best ⌨️ (60 s time test by default)
- **Panel**:
  - personal bests for the selected mode (time, words, quote, zen or custom)
  - your last test and your streak (current and max)
  - a GitHub-style activity graph of the days you typed over the last year
- **Settings**:
  - theme (system / light / dark)
  - accent color, including a monochrome option
  - test mode
  - which personal best is shown in the menu bar
- **Auto refresh** every 5 minutes, or manually with the ↻ button
- **Launch at login** (optional)
- **Private**: your ApeKey is stored in the macOS Keychain, never in plain text. The app only talks to `api.monkeytype.com`.

## Requirements

- macOS 14 Sonoma or later
- A Mac with Apple Silicon
- A Monkeytype account

## Installation

TypeBar has no prebuilt download yet, so build it from source:

1. Install Xcode (from the App Store) and [XcodeGen](https://github.com/yonaskolb/XcodeGen):
   ```bash
   brew install xcodegen
   ```
2. Clone, build and install:
   ```bash
   git clone https://github.com/SwayLE3/TypeBar.git
   cd TypeBar
   xcodegen generate
   xcodebuild -project TypeBar.xcodeproj -scheme TypeBar -configuration Release -derivedDataPath build build
   cp -R build/Build/Products/Release/TypeBar.app /Applications/
   open /Applications/TypeBar.app
   ```

TypeBar is a menu bar app: it has no Dock icon and no window. Look for `⌨️ —` at the top right of your screen.

### Opening a downloaded copy

The app is not notarized by Apple. If you got TypeBar from someone else instead of building it yourself, macOS blocks it on the first launch. To open it:

1. Open TypeBar, then click **Done** on the warning.
2. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to TypeBar.

Or, from the Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/TypeBar.app
```

You only need to do this once.

## Getting started

TypeBar uses a Monkeytype **ApeKey** to read your stats.

1. Click `⌨️ —` in the menu bar, then **Open my Ape Keys**. You can also go to [monkeytype.com/account-settings → Ape Keys](https://monkeytype.com/account-settings?tab=apeKeys) yourself.
2. Click **generate new key**, then **activate** it. Keys are inactive by default.
3. Copy the key, then click **Paste** and **Save** in TypeBar.

The first time, macOS asks whether TypeBar may access the Keychain. Enter your password and choose **Always Allow**.

Use the **Key** button at the bottom of the panel to change your key or sign out.

## Notes

- **Rate limits**: Monkeytype allows 60 requests per hour for each kind of data. Auto refresh uses 12 per hour, which leaves plenty of room for manual refreshes.
- **Day boundaries**: Monkeytype counts days in UTC, so a test taken just after midnight local time may appear on the previous day in the activity graph, just like on the website.
- **Keychain prompt after a rebuild**: TypeBar is signed locally, so every new build looks like a new app to macOS. You may be asked for Keychain access again once after installing a new build.

## Development

The Xcode project is generated from `project.yml` and is not committed. Run `xcodegen generate` after you change `project.yml` or add or remove files.

```
Sources/
├── TypeBarApp.swift      # App entry point, menu bar extra and panel UI
├── StatsStore.swift      # App state, refresh loop, settings, Keychain storage
├── MonkeytypeAPI.swift   # Monkeytype API client (ApeKey auth)
├── ActivityGraph.swift   # GitHub-style activity graph
└── Settings.swift        # Test modes, themes and accent colors
```

- **Language**: Swift 6 with strict concurrency
- **Frameworks**: SwiftUI and Apple frameworks only, no third-party dependencies
- **API**: the [Monkeytype API](https://api.monkeytype.com/docs). Response formats were checked against [`packages/contracts`](https://github.com/monkeytypegame/monkeytype/tree/master/packages/contracts).

## Support

If you enjoy TypeBar, you can support me on [PayPal](https://paypal.me/julesWIN10) ♥

## License

[MIT](LICENSE) © Durot Jules

---

TypeBar is an unofficial project. It is not affiliated with Monkeytype.
