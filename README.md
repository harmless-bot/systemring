# SystemRing

SystemRing puts the macOS controls you reach for most in a liquid-glass ring at your pointer. Turn the volume down, dim a display, move a window, or start a focus timer in one gesture. Give different apps their own layout so the tools you need are where you expect them.

[Download SystemRing](https://github.com/harmless-bot/systemring/releases/latest) · [Open source](docs/CREDITS.md) · [Contact](docs/CONTACT.md)

## What it does

| Feature | What it saves you |
| --- | --- |
| System controls at the pointer | Adjust system or per-app volume, brightness, and room dimming. Use quick levels to jump to a preset, or hold Shift for fine steps. |
| Rings for different apps | Assign a layout to your browser, editor, or media player in Ring Studio. Build slices for app launches, shortcuts, menu commands, and multi-step scenes. |
| Window and workspace tools | Snap windows, move them to another display, restore their positions, or jump to a recent app. |
| Capture and text tools | Take a screenshot, copy a capture to the clipboard, or extract text from a selected area using on-device recognition. |
| Focus controls | Start a focus or break timer, keep your Mac awake, or use the wind-up timer for a custom duration. |
| A ring you can tune | Pick from 22 themes with their own glass surfaces and motion. Adjust size, sound, haptics, triggers, and motion, or use macOS Reduce Motion. |
| Practice and portability | Test gestures with simulated values, preview themes live, and export individual rings or a full library backup. |

## Get started

1. Download the DMG from [Releases](https://github.com/harmless-bot/systemring/releases/latest) and drag **SystemRing** to **Applications**.
2. Open **SystemRing** and use **Ring Practice** to learn the controls. Hold **Fn**, aim at a slice, and release. Use two fingers to scroll a knob, or turn a mouse wheel. Press **Esc** to cancel.
3. For the ring over other apps, allow **Accessibility** from SystemRing’s **Permissions** screen. If your keyboard handles **Fn** differently, set a shortcut in **Triggers & Feel**.

The DMG contains a universal build for Apple silicon and Intel Macs running macOS 15 or later. This release uses an ad-hoc signature and has no Apple notarization. If macOS blocks the download, you can build and run your own copy from the source below.

## Privacy and macOS permissions

SystemRing requires no accounts or API keys and has no telemetry or background upload code. Settings and ring layouts are stored locally. User-selected actions can open another app, run an Apple Shortcut, or open a link using its system handler.

- **Accessibility** powers the global ring, shortcuts, and window placement.
- **Automation** is requested by actions that control supported apps.
- **Screen & System Audio Recording** is used for capture, on-device text recognition, and per-app audio.
- Recent text clips are optional and kept in memory. Ring exports and backups can include configured paths, shortcut names, and app associations. Review an export before sharing it.
- Raw trackpad gestures and some display controls use private macOS frameworks. Availability can vary with the OS version, display, and input hardware.
- Media controls use the macOS media keys. The playback speed knob needs an accessible speed slider under the pointer.

## Build from source

Use macOS 15 or later and Xcode with the Metal Toolchain installed. The project uses Swift, SwiftUI, AppKit, Objective-C, and Metal, with no external package dependencies.

```sh
swift test -c release
./build.sh
open build/SystemRing.app
```

Run `./release.sh` to build a universal app, the DMG, and its SHA-256 checksum. To regenerate the original, procedurally drawn backdrops, run `swift Packaging/Artwork.swift Sources/SystemRing/Artwork`.

Check a downloaded DMG by putting its matching `.sha256` file in the same folder and running `shasum -a 256 -c SystemRing-1.2.0.dmg.sha256`.

SystemRing is released under the [MIT License](LICENSE).
