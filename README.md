# SwipePad

<img src="Resources/SwipePad-icon-1024.png" alt="SwipePad icon" width="128">

**Control your Mac from the edges of the trackpad.** Slide up and down the sides to change
volume and brightness, slide along the top to move through a video, swipe along the bottom
to skip songs, and tap with three fingers to play or pause.

SwipePad is a free menu bar app for MacBooks (macOS 13 or newer, built-in Force Touch
trackpad). It is a customized version of [SlideSense](https://github.com/shashvat1965/slidesense)
by shashvat1965.

```
            ┌──────── top: seek in the video / song ────────┐
            │                                               │
 brightness │                                               │ volume
 (up/down)  │                                               │ (up/down)
            │                                               │
            └──────── bottom: next / previous song ─────────┘
                   tap with 3 fingers anywhere = play / pause
```

## Features

| | |
|---|---|
| **Right edge → volume** | Slide up or down. |
| **Left edge → brightness** | Slide up or down. |
| **Top edge → seek** | Slide sideways to move backward or forward in the song or video that is playing. The screen shows the time, like `1:50 / 6:04`. |
| **Bottom edge → next / previous** | One sideways swipe skips one song. |
| **Three-finger tap → play / pause** | One tap with three fingers, anywhere on the trackpad. |
| **Second Finger mode** | Rest one finger on the trackpad and slide with another. Nothing happens by accident while you use the trackpad normally. |
| **macOS-style HUD** | The on-screen display looks like the real macOS volume control. |
| **Smart gestures** | Normal two-finger scrolling and swiping are ignored, so they never change your volume. |

Every feature can be turned on or off in **Settings**.

## Install

1. Go to **[Releases](https://github.com/m-alixn/SwipePad/releases/latest)** and download `SwipePad-1.0.0.zip`.
2. Unzip it and drag **SwipePad** into your **Applications** folder.
3. Open it. macOS will say it **can't check the app for malware**, because the app is not from the App Store or a paid Apple developer account. To open it anyway:
   - Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to SwipePad.
   - Then open SwipePad again and click **Open**.
4. SwipePad appears as a small trackpad icon in the **menu bar** (top right of the screen). There is no Dock icon.
5. For play/pause and next/previous, give it **Accessibility** access: **System Settings → Privacy & Security → Accessibility**, then turn **SwipePad** on. Volume, brightness and seeking work without it.

**Tip:** to avoid accidental changes, open **Settings** from the menu bar icon and set **Require Modifier** to **Second Finger**.

## Build it yourself

You need a Mac with Xcode or the Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/m-alixn/SwipePad.git
cd SwipePad
./scripts/install.sh        # builds SwipePad.app and copies it to /Applications
```

If you only want the app bundle without installing it, run
`./scripts/build-app.sh` (or `make app`). Set `INSTALL_DIR=~/Applications` to
install somewhere other than `/Applications`.

## Good to know

- **Offline by design.** SwipePad makes no network calls at all: no analytics, no telemetry, no accounts and no update checks. Everything runs locally; new versions are installed manually.
- **Seeking** uses Apple's private "Now Playing" system. It works on current macOS, but a future macOS update could block it.
- **Next / previous** sends the same keys as the ⏮ / ⏭ keys on your keyboard, so it works with the players that respond to those keys (Music, Spotify, YouTube in a browser, and others).

## Thank you

A big thank you to **[shashvat1965](https://github.com/shashvat1965)** for creating
[SlideSense](https://github.com/shashvat1965/slidesense) and sharing it as open source.
SwipePad would not exist without it. If you like SwipePad, please give SlideSense a ⭐ too.

## Credits and license

SwipePad is based on [SlideSense](https://github.com/shashvat1965/slidesense) by shashvat1965,
which did the hard work of reading the trackpad, the HUD and the volume and brightness control.
SwipePad adds Second Finger mode, top-edge seeking, the three-finger tap, the new HUD and icon,
and fixes for media keys and accidental triggers.

MIT License. See [LICENSE](LICENSE).
