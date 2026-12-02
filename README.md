<p align="center">
  <img src="docs/media/systemring-icon.png" width="104" height="104" alt="">
</p>
<h1 align="center">SystemRing</h1>
<p align="center">Volume, brightness, windows, and shortcuts in one ring at your pointer.</p>
<p align="center">
  <strong><a href="https://github.com/harmless-bot/systemring/releases/latest">Download for macOS ↓</a></strong>
  · <a href="https://github.com/harmless-bot/systemring/releases/download/v1.2.0/SystemRing-Demo.mp4">Watch the MP4</a>
</p>
<p align="center">macOS 15 or later · Apple silicon and Intel</p>
<p align="center">
  <img src="docs/media/systemring-demo.gif" width="600" alt="Screen recording of the SystemRing preview. Aurora, Ocean, Holographic, and Prism bend as the pointer moves, and quick volume levels fan out above the ring.">
</p>

## SystemRing on the desktop

<p align="center">
  <img src="docs/media/systemring-live.gif" width="720" alt="SystemRing opening above the GitHub page and adjusting brightness and volume, with quick levels fanning out around the ring.">
</p>

## Make it your own

| 22 built-in themes | Your shortcuts, in one ring |
| --- | --- |
| [![Theme gallery with the Aurora preview and a grid of themes](docs/media/theme-gallery.webp)](docs/media/theme-gallery.webp) | [![Ring Studio showing the eight editable slices and center knob](docs/media/ring-studio.webp)](docs/media/ring-studio.webp) |

- **Turn and tap.** Scroll to adjust volume, brightness, or dimming. Hold Shift for fine steps, or pause on a knob to reveal quick levels.
- **Choose what goes where.** Give different apps their own rings. Add window layouts, focus timers, screenshots, or your own shortcuts.

## Get started

1. Open the [DMG](https://github.com/harmless-bot/systemring/releases/latest) and drag SystemRing into Applications.
2. Try **Ring Practice** with simulated values. Hold **Fn**, aim at a slice, and release. Scroll to turn a knob or press **Esc** to cancel.
3. Use SystemRing’s **Permissions** screen to enable Accessibility for the ring over other apps. Change the trigger under **Triggers & Feel**.

The download uses an ad-hoc signature. If macOS blocks it, build a local copy from the source below.

<details>
<summary>Permissions and privacy</summary>

- **Accessibility** enables the global ring, shortcuts, and window placement.
- **Automation** is requested when an action controls another app.
- **Screen & System Audio Recording** powers capture, on-device text recognition, and per-app audio.
- Settings stay local. SystemRing uses no accounts, API keys, telemetry, or background uploads. The optional recent text clips feature keeps clips in memory. Ring exports may contain paths, shortcut names, and app associations.
- Some trackpad and display functions use private macOS frameworks, so availability varies by OS and hardware. Playback speed requires an accessible speed slider under the pointer.

</details>
<details>
<summary>Build from source and verify the download</summary>

Use macOS 15 or later and Xcode with the Metal Toolchain.

```sh
swift test -c release
./build.sh
open build/SystemRing.app
```

Run `./release.sh` to build the universal DMG and its SHA-256 checksum. Regenerate the original backdrops with `swift Packaging/Artwork.swift Sources/SystemRing/Artwork`.

Put the DMG and its matching checksum in the same directory, then run `shasum -a 256 -c SystemRing-1.2.0.dmg.sha256`.

</details>

[MIT License](LICENSE) · [Open source](docs/CREDITS.md) · [Contact](docs/CONTACT.md)
