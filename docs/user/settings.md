---
description: "Tour HotEdge's System Settings-style panes for trackpad, edge actions, corner actions, media, Music Behavior, paused apps and startup options."
---
# Settings

Open HotEdge's Settings window from the menu bar (**Settings…**, ⌘,) or by reopening
HotEdge when its menu bar icon is hidden. The window follows the macOS System Settings
layout: a sidebar groups the panes under **Gestures** (**Trackpad**, **Edges**, **Corners**
and **Media**) and **App** (**Behavior** and **General**), with a search field at the top
that filters the panes by name, description or the setting labels they contain;
every word you type must match. Selecting a pane shows a large title and description above
its grouped form.

## Trackpad (experimental trackpad configurator)

![Settings — Trackpad pane](../screenshots/settings-trackpad.png){ .screenshot width="420" height="505" }

The **Trackpad** pane is an interactive map of the trackpad:

1. Select an edge, corner or the center three-finger area.
2. Turn that region on or off and choose its action.
3. For an edge, choose its middle double-tap app and switch.
4. Adjust **Sensitivity** across every edge from the slider at the top of the pane.

The Trackpad pane edits the same settings as the other panes; changes appear in both
places. A selected region's controls are dimmed and disabled while the region itself is
off. The **Gesture Type** label is a read-only summary; the two-finger edge model is always
used for edge slides. Edge middle double-taps ignore **Bottom Quarter Only**, which
restricts side-edge slides and swipes to the lower quarter.

## Edges

![Settings — Edges pane](../screenshots/settings-edges.png){ .screenshot width="420" height="505" }

- **Edge Actions** — assign **Volume**, **Brightness**, **Seek** or **Media** to each of the
  left, right, top and bottom edges. Use **Trackpad** to switch individual edges on or off.
- **Gesture Area** — **Edge Width** controls how far in from each edge counts as that edge
  (5% by default, adjustable up to 45%). **Bottom Quarter Only** limits side-edge gestures to
  the lower quarter of the trackpad.
- **Sensitivity** — controls how far a slide must travel to cover the full range (1.10× by
  default, adjustable from 0.50× to 2.50×).

## Corners

![Settings — Corners pane](../screenshots/settings-corners.png){ .screenshot width="420" height="505" }

- **Corner Double-Taps** — choose an action and enable switch for each corner. Actions are
  **Mute / Unmute**, **Lock Screen**, **Enable Low Power Mode** and **Show Desktop**.
  Defaults are Top Left → Lock Screen, Top Right → Mute / Unmute, Bottom Left → Enable Low
  Power Mode and Bottom Right → Show Desktop.

## Media

![Settings — Media pane](../screenshots/settings-media.png){ .screenshot width="420" height="505" }

- **Media Edges** — turn **Reverse Swipe** on to flip the skip direction on edges assigned
  to Media.
- **Edge Middle Double-Taps** — choose an app and enable switch for the middle of each edge.
  Defaults are Top Middle → Finder, Bottom Middle → Music, Left Middle → Alacritty and Right
  Middle → Safari.
- **Tap Gestures** — toggle **Three-Finger Tap to Play/Pause**.

## Behavior

![Settings — Behavior pane](../screenshots/settings-behavior.png){ .screenshot width="420" height="505" }

- **While Sliding** — **Freeze Cursor** stops the pointer moving during a slide (on by
  default). **Precise Sliding** uses fine 1/64 steps (off by default). **Fine Control with
  ⇧⌥** uses fine steps while Shift and Option are held (on by default).
- **Tap Protection** — **Typing Tap Protection** sets how long corner double-taps,
  edge-middle double-taps and three-finger taps are ignored after a key press. The default
  is 1000 ms; set it to **Off** to disable it.
- **Haptics** — a soft tick for every step of a level, on by default, with **Light**,
  **Medium** or **Strong** strength.

## General

![Settings — General pane](../screenshots/settings-general.png){ .screenshot width="420" height="505" }

- **Permissions** — shows whether Accessibility is granted and opens System Settings when it
  is not. Volume, brightness and mute still work without it; it enables the native macOS HUD
  and media keys.
- **Music Behavior** — opens the **Automatic Music Pausing** subscreen. See
  [Music Behavior](music-behavior.md).
- **Paused Apps** — add applications where HotEdge should turn all gestures off while they
  are in front. Remove an app with its minus button.
- **Startup & Menu Bar** — **Open at Login** starts HotEdge when you log in (on by default;
  requires the app bundle). **Show Menu Bar Icon** hides the menu bar item while the app
  keeps running; reopen HotEdge to show Settings again.
- **Application** — **Quit HotEdge** and **Restore Defaults…**. Restoring resets every
  setting after a confirmation prompt.
- **About HotEdge** — shows the version, creator, license and links to the repository and
  update instructions. Updates are installed manually or with `brew upgrade --cask hotedge`.

The General pane is taller than the window; scroll to reach the remaining sections.

## Restoring or resetting settings

Use **Settings → General → Application → Restore Defaults…** to reset every option at once.

For a manual reset, quit HotEdge, delete its stored settings key, and write an empty JSON
object so legacy SwipePad or SlideSense preferences are not imported again:

```sh
defaults delete io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1
defaults write io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1 -data 7b7d
```

Then open HotEdge again. These commands touch only HotEdge's settings and leave SwipePad and
SlideSense preferences intact. This resets settings only; it does not remove the app.
