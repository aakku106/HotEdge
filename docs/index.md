---
description: "HotEdge is a free, local-only macOS menu bar app that controls volume, brightness, media, seeking and apps with MacBook trackpad edge gestures."
---
# HotEdge

**Control your Mac from the edges of the trackpad.**

HotEdge is a free, local-first menu bar app for MacBooks with a built-in Force Touch
trackpad. Rest one finger on the trackpad, slide along an edge with the other, and control
volume, brightness, playback, media and your favorite apps.

<p align="center">
  <img src="social-preview.png" alt="HotEdge — Volume, brightness and media on the edges of your trackpad" width="680" height="357">
</p>

## What it does

- **Edge gestures** — two-finger slides and swipes control volume, brightness, seeking and
  media from the four edges of the trackpad.
- **Edge middle double-taps** — double-tap the middle of an edge to open Finder, Music,
  Alacritty, Safari or your own app choices.
- **Corner double-taps** — double-tap a corner with one finger to lock the screen, mute,
  enable Low Power Mode or show the desktop.
- **Three-finger tap** — tap once with three fingers anywhere to play or pause.
- **Native macOS HUD** — volume, brightness and mute use Apple's own HUD when Accessibility
  is granted, with HotEdge's HUD as the automatic fallback.
- **Music Behavior (opt-in)** — pause background music while YouTube plays, while a
  supported browser outputs audio, or while chosen apps are open or in front.
- **Built for real typing** — tap protection prevents accidental taps after key presses,
  and you can pause HotEdge in chosen apps or from the menu bar.
- **Local and private** — the app makes no network calls and has no analytics, telemetry,
  accounts or update checks.

**Default layout** (every edge can be reassigned in Settings):

```
            ┌──────── top: seek in the video / song ────────┐
            │                                               │
 brightness │                                               │ volume
 (up/down)  │                                               │ (up/down)
            │                                               │
            └──────── bottom: next / previous song ─────────┘
                   tap with 3 fingers anywhere = play / pause
  middle double-taps: top Finder · bottom Music · left Alacritty · right Safari
  corner double-taps (1 finger): TL lock · TR mute · BL low power · BR show desktop
```

## Start here

<div class="grid cards" markdown>

-   :material-download:{ .lg .middle } **Install HotEdge**

    ---

    Install with Homebrew or download the latest release, then grant Accessibility if you
    want the native HUD and media keys.

    [:material-arrow-right: Getting started](user/getting-started.md)

-   :material-gesture-two-double-tap:{ .lg .middle } **Learn the gestures**

    ---

    Understand the two-finger edge model, middle and corner double-taps, fine control and
    tap protection.

    [:material-arrow-right: Gestures](user/gestures.md)

-   :material-cog-outline:{ .lg .middle } **Configure Settings**

    ---

    Tour the Trackpad, Edges, Corners, Media, Behavior and General panes, including
    permissions, paused apps and the menu bar.

    [:material-arrow-right: Settings](user/settings.md)

-   :material-code-braces:{ .lg .middle } **Build or contribute**

    ---

    Set up the Swift package, run the tests and snapshots, debug on real hardware or cut a
    release.

    [:material-arrow-right: Developer guide](developer/setup.md)

</div>

!!! note "Local and private by design"

    HotEdge runs entirely on your Mac. It makes no network connections, has no updater,
    analytics or accounts, and sends nothing anywhere. See
    [Privacy and permissions](user/privacy.md) for the permissions it may request and how
    your data stays on-device.

## Project links

- [User guide](user/getting-started.md)
- [Developer guide](developer/setup.md)
- [GitHub repository](https://github.com/aakku106/HotEdge)
- [Releases](https://github.com/aakku106/HotEdge/releases)
- [Changelog](https://github.com/aakku106/HotEdge/blob/main/CHANGELOG.md)
- [Roadmap](https://github.com/aakku106/HotEdge/blob/main/ROADMAP.md)
- [Contributing](https://github.com/aakku106/HotEdge/blob/main/CONTRIBUTING.md)
- [Security policy](https://github.com/aakku106/HotEdge/blob/main/SECURITY.md)
