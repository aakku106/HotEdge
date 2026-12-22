# Gestures

HotEdge maps gestures to the edges, edge-middle regions and corners of your trackpad. Every
edge slide and swipe uses the **two-finger model**: rest one finger on the trackpad away
from the edges and slide or swipe along an edge with the other. Ordinary one-finger
trackpad use is ignored, apart from corner and edge-middle double-taps.

## Default layout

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

| Region | Default action | Gesture |
| --- | --- | --- |
| Left edge | Brightness | Two-finger slide up or down |
| Right edge | Volume | Two-finger slide up or down |
| Top edge | Seek | Two-finger slide left or right |
| Bottom edge | Media | Two-finger swipe left or right to skip tracks |
| Edge middles | Open an app | Double-tap the middle of an edge |
| Corners | Lock, mute, Low Power Mode, Show Desktop | One-finger double-tap |
| Anywhere | Play / pause | One three-finger tap |

Every edge can be assigned any action (Volume, Brightness, Seek or Media) in
**Settings → Edges** or **Settings → Trackpad**, and switched on or off independently in
**Settings → Trackpad**.

## Edge actions

### Volume and brightness

Slide with two fingers along an edge assigned to Volume or Brightness to change the level.
Volume and brightness on the top or bottom edges increase left to right; on the left or
right edges they increase as you slide upward.

Hold **⇧⌥** while sliding for finer steps when **Fine Control with ⇧⌥** is on. Turn on
**Precise Sliding** in **Settings → Behavior** to always use finer steps. Normal steps are 1/16
of the range; fine steps are 1/64.

### Seek

Slide along an edge assigned to Seek — horizontally on the top or bottom edge, vertically
on a side edge — to move backward or forward through the current song or video. HotEdge
shows the time on its HUD, such as `1:50 / 6:04`.

Seeking uses Apple's private Now Playing system so it can work with many local players. A
future macOS update could change or block that system.

### Media

On an edge assigned to Media, swipe with two fingers along the edge — left or right on the
top or bottom edge, up or down on a side edge — to skip to the next or previous track.
Turn on **Reverse Swipe** in **Settings → Media** to flip that direction.

Double-tap the edge to play or pause when **Tap to Play/Pause** is on. If an edge's middle
app is enabled, it owns double-taps in that region instead and launches the app; turn the
middle app switch off to get play/pause back.

Next and previous send the same media keys as a keyboard, so they work with players that
respond to those keys, including Music, Spotify and browser players.

## Edge middle double-taps

Double-tap the middle portion of an edge with one or two fingers to open its assigned app.
Corners are excluded from the middle region, and an edge must be enabled for its middle
double-tap to work. Side-edge middle double-taps also work when **Bottom Quarter Only** is
on.

Defaults:

| Edge middle | Default app |
| --- | --- |
| Top middle | Finder |
| Bottom middle | Music |
| Left middle | Alacritty |
| Right middle | Safari |

Choose an app and switch each edge's middle double-tap on or off in **Settings → Media →
Edge Middle Double-Taps**, or select an edge in **Settings → Trackpad**.

An enabled middle app takes priority over double-tap play/pause on a Media edge. Turn the
middle app switch off for that edge if you want double-tap play/pause there.

## Corner double-taps

Double-tap a corner with **one finger** to run its action. Corners are separate from the
two-finger edge gestures and can be switched on or off individually in **Settings →
Corners → Corner Double-Taps**, or in **Settings → Trackpad**.

| Corner | Default action |
| --- | --- |
| Top left | Lock Screen |
| Top right | Mute / Unmute |
| Bottom left | Enable Low Power Mode |
| Bottom right | Show Desktop |

You can assign any corner to **Mute / Unmute**, **Lock Screen**, **Enable Low Power Mode** or
**Show Desktop**.

!!! note "Low Power Mode permission"

    Enabling Low Power Mode tries passwordless `sudo pmset` first and otherwise asks for
    administrator approval with a macOS prompt. Cancel the prompt without changing anything.

## Three-finger tap

Tap once with three fingers anywhere on the trackpad to play or pause. Toggle this in
**Settings → Media → Tap Gestures**.

## Fine control, cursor and haptics

Use **Settings → Behavior** to tune how gestures feel:

- **Freeze Cursor** keeps the pointer still while you slide along an edge.
- **Precise Sliding** uses fine 1/64 steps instead of the normal 1/16 steps.
- **Fine Control with ⇧⌥** uses fine steps while Shift and Option are held.
- **Haptics** gives a soft tick for every step of the level, with Light, Medium or Strong
  strength.

## Tap protection after typing

After a key press, HotEdge ignores accidental **corner double-taps**, **edge-middle
double-taps**, **Media double-tap play/pause** and **three-finger taps** for the configured
cooldown (1 second / 1000 ms by default). Contacts held through typing are ineligible for
taps until they lift.

Two-finger edge slides still work during the cooldown. Adjust **Typing Tap Protection** from
Off up to 1.5 seconds in **Settings → Behavior**.

## Pausing gestures

Gestures turn off while a menu-bar pause is active or while the frontmost app is in
**Settings → General → Paused Apps**. Use the menu bar's **Resume**, **Pause for 1 Hour**,
**Pause Until Resumed** and **Enabled** items to control gestures without opening Settings.
An in-progress gesture is dropped when pause starts, so it cannot keep changing a level.
