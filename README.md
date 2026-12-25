# HotEdge

<img src="Resources/HotEdge-icon-1024.png" alt="HotEdge icon" width="128">

**Control your Mac from the edges of the trackpad.** HotEdge is a free, open-source,
local-only **macOS menu bar app for MacBook trackpad gestures**. It turns built-in
Force Touch trackpad edge slides, swipes, taps and double-taps into volume, brightness,
seeking, media and app controls, so you can control your Mac without leaving the trackpad.
It is a customized version of [SwipePad](https://github.com/m-alixn/SwipePad), itself a
fork of [SlideSense](https://github.com/shashvat1965/slidesense) by shashvat1965.

<p align="center">
  <img src="docs/social-preview.png" alt="HotEdge — control volume, brightness, media and apps with MacBook trackpad edge gestures" width="720" height="378">
</p>

**[Documentation](https://www.adarashagaihre.com.np/HotEdge/)** ·
[Getting started](https://www.adarashagaihre.com.np/HotEdge/user/getting-started/) ·
[Gestures](https://www.adarashagaihre.com.np/HotEdge/user/gestures/) ·
[Settings](https://www.adarashagaihre.com.np/HotEdge/user/settings/) ·
[Developer guide](https://www.adarashagaihre.com.np/HotEdge/developer/setup/) ·
[Contributing](CONTRIBUTING.md) ·
[Roadmap](ROADMAP.md)

## Features

- **Two-finger edge gestures:** rest one finger on the trackpad and slide an edge with the
  other. Assign **Volume**, **Brightness**, **Seek** or **Media** to each of the four edges
  independently, or switch an edge off.
- **Default layout:**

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

- **Edge middle double-taps:** double-tap the middle of any edge to open an assigned app,
  with one or two fingers. Defaults: Finder (top), Music (bottom), Alacritty (left), Safari
  (right).
- **Corner double-taps:** double-tap a corner with one finger to lock the screen, mute,
  enable Low Power Mode or show the desktop.
- **Three-finger tap:** play or pause media anywhere on the trackpad.
- **Music Behavior (opt-in):** automatically pause background music while YouTube plays in
  a supported browser, while any supported browser outputs audio, or while chosen apps are
  open or in front — then resume only the music HotEdge paused. Works with Music, Spotify
  and other local media apps.
- **Fine control:** hold **⇧⌥** while sliding for finer steps, or enable **Precise Sliding**
  for 1/64 steps.
- **Smart and safe:** normal scrolling and one-finger touches are ignored, and taps are
  suppressed briefly after typing.
- **Native macOS HUD:** volume, brightness and mute use Apple's own HUD when Accessibility
  is granted, with an automatic fallback to HotEdge's custom HUD and direct control.
- **Pause anytime:** pause all gestures for 1 hour or until resumed, or automatically in
  chosen apps (for games and drawing apps).

Every gesture and optional behavior is configurable in **Settings** — see the
[User guide](https://www.adarashagaihre.com.np/HotEdge/user/getting-started/).

## Install

### Homebrew

```sh
brew tap aakku106/tap
brew install --cask hotedge
```

Update later with `brew upgrade --cask hotedge`.

### Download

1. Download the latest `HotEdge-*.zip` from
   [Releases](https://github.com/aakku106/HotEdge/releases/latest), unzip it and move
   **HotEdge** to **Applications**.
2. Open HotEdge. macOS may say it can't check the app for malware because it is not
   notarized; go to **System Settings → Privacy & Security**, click **Open Anyway** next to
   HotEdge, then open it again.
3. HotEdge appears as a trackpad icon in the **menu bar**; there is no Dock icon.
4. For the native macOS HUD and media keys, enable HotEdge in **System Settings → Privacy
   & Security → Accessibility**. Without it, volume, brightness and mute still work using
   HotEdge's own HUD and direct level control; Next and Previous on Media edges send media
   keys and need Accessibility.

Prebuilt releases require Apple silicon. On an Intel Mac, build from source below.

## Build from source

You need macOS 13 or later and Xcode or the Command Line Tools
(`xcode-select --install`). There are no third-party Swift dependencies.

```sh
git clone https://github.com/aakku106/HotEdge.git
cd HotEdge
make build           # swift build
make test            # swift test
make install         # builds HotEdge.app and copies it to /Applications
```

Run `make app` to build `HotEdge.app` without installing, `make run` to build and open it,
or `INSTALL_DIR=~/Applications make install` to install elsewhere. For a local test build
that doesn't replace your installed app, use `make dev` → `XHotEdge.app`. See the
[Development setup](docs/developer/setup.md) and [Testing](docs/developer/testing.md)
guides for details. No code-signing certificates are required.

## Documentation site

The documentation site is built from `docs/` with Material for MkDocs:

```sh
make docs-serve      # preview at http://127.0.0.1:8000/
make docs-build      # strict build into site/
```

`make docs-serve` and `make docs-build` create an ignored `.venv-docs/` environment and
install `requirements-docs.txt` on first use. `.github/workflows/docs.yml` builds the site
with strict checks on documentation pull requests and deploys it to GitHub Pages from
`main` (one-time setup: **Settings → Pages → Build and deployment → Source → GitHub
Actions**). The published site is <https://www.adarashagaihre.com.np/HotEdge/>.

For AI agents and LLM crawlers, the documentation publishes an
[llms.txt](https://www.adarashagaihre.com.np/HotEdge/llms.txt) index and a single-file
[llms-full.txt](https://www.adarashagaihre.com.np/HotEdge/llms-full.txt); every page is
also available as Markdown at its `.md` path.

## Privacy

HotEdge works entirely on your Mac. The shipped app makes **no network connections** and
has no updater, analytics, telemetry or accounts.

- Trackpad input is used only to recognize gestures and is not stored.
- Settings are stored locally in your user preferences.
- Music Behavior is off by default. When enabled, it uses local Now Playing data, local
  audio activity and Apple Events (Automation permission) to check supported browser tabs
  for YouTube playback and to control local music apps. Tab details are not saved or
  logged.
- Accessibility is used for media keys and the native HUD. Without it, volume, brightness
  and mute fall back to HotEdge's own HUD and direct control; Next and Previous send media
  keys and require Accessibility.

See [Privacy and permissions](https://www.adarashagaihre.com.np/HotEdge/user/privacy/) for the
full details.

## Frequently asked questions

### Is HotEdge a MacBook trackpad gesture app?

Yes. HotEdge is a macOS menu bar utility for MacBooks with a built-in Force Touch
trackpad. It adds edge gestures for volume, brightness, video and music seeking, media
keys and app shortcuts, plus configurable corner and edge double-taps and a three-finger
play/pause tap.

### Is HotEdge free and open source?

Yes. HotEdge is free to install and use, and its source code is available under the MIT
License on [GitHub](https://github.com/aakku106/HotEdge). Prebuilt releases support Apple
silicon Macs; Intel Macs can build from source.

### Does HotEdge send any data over the internet?

No. HotEdge works entirely on your Mac and makes no network connections. There are no
accounts, analytics, telemetry or update checks. See
[Privacy and permissions](https://www.adarashagaihre.com.np/HotEdge/user/privacy/).

### Does HotEdge need Accessibility permission?

Accessibility is optional. It enables media keys and lets the native macOS HUD replay
volume, brightness and mute changes. Without it, volume, brightness and mute still work
through HotEdge's own HUD and direct control, and Next/Previous media keys require
Accessibility.

### Which Macs and macOS versions are supported?

HotEdge requires macOS 13 Ventura or later and a MacBook with a built-in Force Touch
trackpad. Prebuilt Homebrew and GitHub release downloads are arm64-only; Intel Macs can
[build from source](docs/developer/setup.md).

## Credits and license

HotEdge is the third fork of [SlideSense](https://github.com/shashvat1965/slidesense) by
shashvat1965, which did the hard work of reading the trackpad, the HUD and volume and
brightness control. [m-alixn](https://github.com/m-alixn) forked it into SwipePad, adding
Second Finger mode, top-edge seeking, the three-finger tap, the segmented HUD and new
icons, direction locks, media-key fixes and reconnect after wake. HotEdge, forked from
SwipePad by [aakku106](https://github.com/aakku106), adds the new name and logo,
local-only distribution, Homebrew cask releases, pause in chosen apps, menu-bar pause and
the HUD and seek fixes.

MIT License. See [LICENSE](LICENSE).
