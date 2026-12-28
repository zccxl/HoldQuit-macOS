# HoldQuit

[简体中文](README.zh-CN.md) · [Website](https://zccxl.github.io/HoldQuit-macOS/) · [Create an effect](docs/Effects.en.md) · [Development notes (中文)](docs/Development.md) · [MIT](LICENSE)

**Hold ⌘Q to quit. Release early to cancel.** HoldQuit is a free macOS menu bar app that prevents accidental Command+Q quits. While you hold the shortcut, the frontmost app’s icon animates at the center of its display. Once the timer fills, HoldQuit requests a normal quit so the app can still ask you to save your work.

**[Download HoldQuit 2.7.4 · Universal DMG](https://github.com/zccxl/HoldQuit-macOS/releases/download/v2.7.4/HoldQuit-2.7.4.dmg)** · [Web editor](https://zccxl.github.io/HoldQuit-macOS/editor/) · [Community Store](https://zccxl.github.io/HoldQuit-macOS/#store) · [Try 22 built-in effects](https://zccxl.github.io/HoldQuit-macOS/#effects) · [Watch the 22-second demo](https://zccxl.github.io/HoldQuit-macOS/media/holdquit.mp4) · [All releases](https://github.com/zccxl/HoldQuit-macOS/releases)

![Orbit, Ember, Lock-on and Pixel playing through the hold and finish phases](docs/images/effects.gif)

*Four effects shown side by side with HoldQuit’s own icon and a one-second hold. In use, you see one effect with the active app’s icon.*

## Download and first run

Requires macOS 14 or later on Apple silicon or Intel. The interface follows your system language. Choose System, English or Simplified Chinese under **General → Language**.

1. Open `HoldQuit-2.7.4.dmg`, drag HoldQuit to Applications, and launch it from there.
2. This build is self-signed and has not been notarized by Apple. If macOS cannot verify the developer or check the app, dismiss the alert. Once you have confirmed the download came from this project, scroll down in **System Settings → Privacy & Security**, find HoldQuit, choose **Open Anyway**, and confirm. The exception applies only to HoldQuit. [Apple’s instructions](https://support.apple.com/en-us/102445)
3. Choose whether to check for updates automatically. HoldQuit skips this prompt if you already made a choice in an earlier version.
4. Open **System Settings → Privacy & Security → Accessibility** and enable HoldQuit so it can intercept ⌘Q.
5. Open settings from the menu bar. Try ⌘Q in **General** to see the elapsed time and whether the hold would have triggered a quit. The default is 0.3 seconds, adjustable from 0.2 to 1 second.
6. Open **Library**. Click a card to preview it and set it as your default, or choose **Preview** from its “…” menu to try it first.

<p align="center">
  <img src="docs/images/library-en.png" width="570" alt="All 22 built-in effects in the HoldQuit Library, with Orbit selected">
</p>

Switching apps, pressing another key, or changing the keyboard mapping for Q cancels a hold. With Reduce Motion enabled, HoldQuit uses a static icon, a progress bar, and a fade.

Upgrading from 2.6 or earlier? Install 2.7.4 once from the DMG. From 2.7 onward, use **Check for Updates** in the menu bar or **Settings → General**. You can turn automatic checks on or off in **General**. When an update is available, HoldQuit asks before downloading and installing it. Sparkle verifies the signed feed on GitHub Pages and checks the download from GitHub Releases before extraction.

## Community Store

Open **Settings → Store**, click a thumbnail to preview it, then choose **Add to Library**. Set it as your default or assign it under **App Rules**. The first collection includes Aurora, Quasar, Solar Flare, Ice Storm, Rose Quartz and Afterglow.

You can also hold a preview on the [web store](https://zccxl.github.io/HoldQuit-macOS/#store) and choose **Open in HoldQuit** to find it in the app. Use **JSON** to download a file for manual import. [Contribute an effect](docs/community/README.md)

Opening or refreshing the Store fetches a public JSON catalog from GitHub Pages. Your keystrokes, app rules and local effects stay on your Mac. A bundled catalog is available offline. Installed copies keep your edits.

<p align="center">
  <img src="docs/images/store-en.png" width="485" alt="Preview six community effects and add them to your library">
</p>

## Choose an effect for each app

In **App Rules**, add an app, select an effect, and press play to preview it with that app’s icon. Try Black Hole for Safari, Ember for Terminal, and Orbit as the default.

Apps in **Excluded apps** handle ⌘Q themselves. Finder starts on this list. Removing an exception restores the app’s previous effect rule. Removing the rule makes the app follow the default.

<p align="center">
  <img src="docs/images/rules-en.png" width="485" alt="Safari and Terminal rules with an exception for Finder">
</p>

## Design your own

[Web editor](https://zccxl.github.io/HoldQuit-macOS/editor/) works on phones and desktops. Choose **Edit** on a Store card or import JSON. Select a layer and property, scrub the timeline and add a keyframe. Adjust its value and easing to the next frame. Hold and Finish have separate timelines. Drafts stay in this browser. Download your JSON and open it in **Library → Import** on your Mac.

Select **New Effect** or **Duplicate and Edit**. Start with Orbit, change three trails to five, then add sparks to **Finish**. Adjust the color, glow, speed, radius, line width, and count. Play the whole animation before saving.

<p align="center">
  <img src="docs/images/editor-en.png" width="570" alt="HoldQuit timeline showing the icon scale curve and orbit layers">
</p>

Each effect is a folder containing one `effect.json` file. Export a JSON file from the card menu and share it. The recipient can import the file or drop the whole folder into the library. HoldQuit reloads changes automatically for the next hold.

```text
~/Library/Application Support/HoldQuit/Effects/
└── my.aurora/
    └── effect.json
```

All 22 built-in effects use this format, including Radar Echo, Total Eclipse, Tape Rewind, Rip Tide, Shutter Cut and Double Firework. Select one in **Library → Built-in** and choose **Duplicate and Edit** to change its keyframes. Start with [Orbit](Resources/Effects/orbit/effect.json) or [Ember](Resources/Effects/ember/effect.json), then explore the [format and example](docs/Effects.en.md).

## Build from source

Install Xcode with a Swift 6 toolchain. From the repository root, run these commands.

```sh
scripts/make-cert.sh
scripts/install.sh
```

The first command creates a local code signing identity named `HoldQuit Dev` in your login keychain. Run it once per Mac. The second command builds, installs, and opens `/Applications/HoldQuit.app`. To build a copy in `dist/`, run `scripts/build.sh`.

Run `scripts/package.sh` to create a universal DMG in `dist/`. You can build and sign locally for free.

## Permissions and data

HoldQuit uses Accessibility to handle the shortcut. Input processing, app rules, and rendering stay on your Mac. Effect packs contain drawing parameters. They have no scripting, keyboard, or process capabilities. The local diagnostic log in `~/Library/Logs/HoldQuit.log` includes app names, process IDs, hold durations, and quit results. Entries are pruned after 30 days.

## Contribute

For an effect, include `effect.json`, a preview, and credits for any assets. For a bug, include the macOS version, keyboard layout, target app, and steps to reproduce. Run `swift test` for core tests. The native integration suite, `scripts/e2e.sh`, uses the foreground briefly and needs Accessibility access for the terminal and development build.

[MIT License](LICENSE) · Copyright © 2026 zccxl
