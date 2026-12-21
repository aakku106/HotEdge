# HotEdge

<img src="Resources/HotEdge-icon-1024.png" alt="HotEdge icon" width="128">

**Control your Mac from the edges of the trackpad.** Every edge slide gesture uses two
fingers: rest one finger on the trackpad and slide with the other. By default, slide up
and down the sides to change volume and brightness, slide along the top to move through a
video, swipe along the bottom to skip songs, and tap with three fingers to play or pause.
Double-tap the middle of an edge to open an app — defaults are Top Middle → Finder,
Bottom Middle → Music, Left Middle → Alacritty and Right Middle → Safari — or double-tap
a corner with one finger to lock the screen, mute, enable Low Power Mode or show the
desktop. You can also assign any of Volume, Brightness, Seek or Media to each edge
independently and choose each middle app and corner action. Music Behavior can pause
background music automatically while a YouTube video plays, while any supported browser
outputs audio, or while chosen apps are open.

HotEdge is a free menu bar app for MacBooks (macOS 13 or newer, built-in Force Touch
trackpad). It is a customized version of [SwipePad](https://github.com/m-alixn/SwipePad),
which is a fork of [SlideSense](https://github.com/shashvat1965/slidesense) by shashvat1965.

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

## Features

|                                             |                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Right edge → volume (default)**           | Slide up or down.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **Left edge → brightness (default)**        | Slide up or down.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **Top edge → seek (default)**               | Slide sideways to move backward or forward in the song or video that is playing. The screen shows the time, like `1:50 / 6:04`.                                                                                                                                                                                                                                                                                                                                                                                        |
| **Bottom edge → next / previous (default)** | One sideways swipe skips one song.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| **Any edge, any action**                    | In **Settings → Edges** (or the interactive **Exp** tab), enable or disable each edge independently and assign Volume, Brightness, Seek or Media. Volume and Brightness on the top or bottom edges increase left-to-right; Seek and Media on the left or right edges advance upward. Media edges also support double-tap play/pause (when their middle app is off) and reverse swipe.                                                                                                                                  |
| **Edge middle double-taps → app launch**    | Double-tap the middle of any edge to open its assigned app — with one finger or with a second resting finger, and with no modifier required. Defaults: **Top Middle** Finder, **Bottom Middle** Music, **Left Middle** Alacritty, **Right Middle** Safari. The middle region excludes corners, and each edge has its own app chooser and enable switch in **Settings → Media** (or the **Exp** tab). An enabled middle app takes priority over Media edge double-tap play/pause; the edge itself must also be enabled. |
| **Corner double-taps → one finger**         | Double-tap any corner with one finger. Defaults: **Top Left** Lock Screen, **Top Right** Mute / Unmute, **Bottom Left** Enable Low Power Mode, **Bottom Right** Show Desktop. Each corner has its own action picker and enable switch in **Settings → Media** (or the **Exp** tab), separate from the two-finger edge gestures. Enabling Low Power Mode asks for administrator approval unless passwordless `sudo` is configured.                                                                                      |
| **Three-finger tap → play / pause**         | One tap with three fingers, anywhere on the trackpad.                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| **Two-finger edge gestures**                | Rest one finger on the trackpad and slide or tap an edge with the other. One-finger touches outside the corner and edge-middle double-taps are ignored, so nothing happens by accident while you use the trackpad normally.                                                                                                                                                                                                                                                                                            |
| **Fine control**                            | Hold **⇧⌥** while sliding for finer steps.                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| **Pause in chosen apps**                    | Turn every gesture off automatically while a game or drawing app is in front.                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| **Music Behavior**                          | Pause background music while YouTube plays in Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera or Chromium, while any of those browsers outputs audio, or while selected apps open or are in front, then resume only the music HotEdge paused. Set it up in **Settings → General → Music Behavior**, with any detected media app or a chosen list of music apps as the source.                                                                                                                                         |
| **Menu-bar pause**                          | Pause all gestures for 1 hour or until you choose Resume.                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| **Hide the menu bar icon**                  | Keep gestures working without using menu bar space; open HotEdge again to show Settings.                                                                                                                                                                                                                                                                                                                                                                                                                               |
| **Native macOS HUD**                        | Volume, brightness and mute show Apple's own macOS HUD when Accessibility is granted, with fine 1/64 steps for Precise Sliding and ⇧⌥ Fine Control. Without permission or when key events cannot be posted, HotEdge automatically falls back to its own HUD and direct level control. Seek, media glyphs, messages and fallback states use HotEdge's HUD, which follows the system light/dark appearance.                                                                                                              |
| **Smart gestures**                          | Normal two-finger scrolling and swiping are ignored, so they never change your volume. Tap gestures are ignored for 500 ms after a key press by default, with the duration configurable in **Settings → Feel → Tap Protection** (set it to Off to disable), so hands brushing the trackpad while typing do not trigger app switches or actions; two-finger edge slides still work. |

Every feature can be turned on or off in **Settings**.

## Install

### Homebrew

```sh
brew tap aakku106/tap
brew install --cask hotedge
```

Update later with `brew upgrade --cask hotedge`.

### Download

1. Go to **[Releases](https://github.com/aakku106/HotEdge/releases/latest)** and download `HotEdge-0.0.2.zip`.
2. Unzip it and drag **HotEdge** into your **Applications** folder.
3. Open it. macOS will say it **can't check the app for malware**, because the app is not from the App Store or a paid Apple developer account. To open it anyway:
   - Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to HotEdge.
   - Then open HotEdge again and click **Open**.
4. HotEdge appears as a small trackpad icon in the **menu bar** (top right of the screen). There is no Dock icon.
5. Give HotEdge **Accessibility** access: **System Settings → Privacy & Security → Accessibility**, then turn **HotEdge** on. Accessibility lets volume, brightness and mute use the native macOS HUD, and lets Media edges and play/pause or next/previous taps send media keys. Without it, HotEdge falls back to its own HUD and direct level control, and all gestures still work.

**Tip:** Every edge slide and swipe gesture uses two fingers to avoid accidental changes; edge-middle and corner double-taps work with one finger. Hold **⇧⌥** while sliding for fine control, or add games and drawing apps to **Settings → General → Paused Apps**.

Prebuilt releases are for Apple silicon Macs. On an Intel Mac, build from source below.

## Build it yourself

You need a Mac with Xcode or the Command Line Tools (`xcode-select --install`).

```sh
git clone git@github.com:aakku106/HotEdge.git
cd HotEdge
./scripts/install.sh        # builds HotEdge.app and copies it to /Applications
```

If you only want the app bundle without installing it, run
`./scripts/build-app.sh` (or `make app`). Set `INSTALL_DIR=~/Applications` to
install somewhere other than `/Applications`.

### Developer test build

To test local changes against your own settings without replacing HotEdge, run
`./scripts/dev-app.sh` (or `make dev`). It builds a separate `XHotEdge.app`
with its own bundle id, stops any running HotEdge, SwipePad or SlideSense,
copies their latest settings into XHotEdge, and opens its Settings window.

**XHotEdge is a local developer test build only — not for daily use.** It may
contain breaking changes or serious bugs. Your installed `HotEdge.app` is left
intact (it is quit while you test), and macOS asks for Accessibility permission
for XHotEdge separately. If a local code-signing certificate or identity is
available, the dev build signs with it so that permission survives rebuilds;
otherwise XHotEdge is ad-hoc signed and macOS asks again after each rebuild.
XHotEdge always keeps its menu bar icon visible and never registers itself to
open at login, even when copied settings say otherwise. Production HotEdge
never imports or copies XHotEdge's settings.

## Good to know

- **Upgrading from SlideSense or SwipePad?** HotEdge copies your saved settings the first time it opens (SwipePad's settings first if both were used). macOS will ask for Accessibility again because the app has a new bundle id.
- **Local and private by design.** The HotEdge app makes no network calls at all: no analytics, no telemetry, no accounts and no update checks. Everything it does runs locally on your Mac; new versions are installed manually or through Homebrew. The configurable typing tap protection only reads how long ago the system saw a key press — it does not log keystrokes and needs no new permission.
- **Music Behavior is local and opt-in.** It is off by default, so a fresh install never prompts for extra permissions; when you enable it, **Pause for Any Browser Audio** is the default trigger. It uses Apple Events — macOS asks for **Automation** permission the first time — to check supported browser tabs for playing YouTube (Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium; Firefox is not supported) and to pause or resume Music and Spotify. The two browser triggers are mutually exclusive: turning on **Pause for YouTube Playback** turns off **Pause for Any Browser Audio** and vice versa, and turning one off never turns the other back on. **Pause for Any Browser Audio** skips the YouTube tab checks entirely and pauses whenever a supported browser outputs audio, resuming after browser audio stops. Other media apps are controlled through the local Now Playing / MediaRemote system, and targeted play/pause on Music or Spotify can also use Apple Events. It only resumes music it paused itself, leaves music you paused manually alone, and never makes network calls.
- **Corner double-taps** need only one finger and are separate from the two-finger edge gestures. Enabling Low Power Mode tries passwordless `sudo pmset` first and otherwise asks for administrator approval with a macOS prompt. Lock Screen and Show Desktop use local macOS system APIs.
- **Edge middle double-taps** launch the app assigned to each edge's middle region. They work with one finger or with a second resting finger, ignore the corner areas and do not require a modifier. An enabled middle app takes priority over Media edge double-tap play/pause; turn the middle app switch off to get play/pause back on a Media edge.
- **Seeking** uses Apple's private "Now Playing" system. It works on current macOS, but a future macOS update could block it.
- **Native HUD and fallback.** Volume, brightness and mute replay the same key events as the keyboard so macOS applies the change and draws its native HUD. If Accessibility is missing or an event cannot be posted, HotEdge automatically switches to its custom HUD and writes levels directly; there is no setting to toggle. Seek, media glyphs and messages always use the custom HUD, which follows the system appearance.
- **Next / previous** sends the same keys as the ⏮ / ⏭ keys on your keyboard, so it works with the players that respond to those keys (Music, Spotify, YouTube in a browser, and others).

## Privacy

HotEdge works entirely on your Mac. It makes no network connections, has no
updater, analytics or accounts, and sends nothing anywhere.

- **Trackpad input** is read only to recognise edge gestures and is not stored.
- **Music Behavior** is off by default. When you turn it on, HotEdge asks
  supported browsers (Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera,
  Chromium) for the active tab's address and title through Apple Events, only
  to tell whether YouTube is playing. macOS asks for **Automation** permission
  first. Tab details are used in memory for that check and are not saved or
  logged. It also uses local audio and Now Playing information to pause and
  resume music.
- **Settings** (gestures, sensitivity, chosen apps) are kept in your user
  preferences on this Mac.
- **Permissions:** Accessibility is used for media keys, and Automation only
  for Music Behavior. You can revoke either in System Settings → Privacy &
  Security.
- **Private macOS APIs:** Lock Screen, Show Desktop and media information use
  undocumented system calls, which may stop working after a macOS update.

## Thank you

A big thank you to **[shashvat1965](https://github.com/shashvat1965)** for creating
[SlideSense](https://github.com/shashvat1965/slidesense) and sharing it as open source.
HotEdge would not exist without it. If you like HotEdge, please give SlideSense a ⭐ too.

## Credits and license

HotEdge is the third fork of [SlideSense](https://github.com/shashvat1965/slidesense) by
shashvat1965, which did the hard work of reading the trackpad, the HUD and the volume and
brightness control. [m-alixn](https://github.com/m-alixn) forked it into SwipePad, adding Second
Finger mode, top-edge seeking, the three-finger tap, the segmented HUD and new icons, direction
locks, media-key fixes and reconnect after wake. HotEdge, forked from SwipePad by
[aakku106](https://github.com/aakku106), adds the new name and logo, local-only distribution,
Homebrew cask releases, pause in chosen apps, menu-bar pause and the HUD and seek fixes.

MIT License. See [LICENSE](LICENSE).
