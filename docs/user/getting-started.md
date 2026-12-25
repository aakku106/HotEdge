---
description: "Install HotEdge on your MacBook with Homebrew or the latest release, grant Accessibility and learn the menu bar controls for trackpad gestures."
---
# Getting started

HotEdge is a menu bar app for MacBooks with a built-in Force Touch trackpad. This guide
gets it installed and explains the first-launch permissions and menu bar controls.

## Requirements

- A MacBook with a built-in Force Touch trackpad.
- macOS 13 Ventura or later.
- Prebuilt releases support Apple silicon Macs. On an Intel Mac, [build from source](../developer/setup.md).
- No account, network connection or paid license is needed.

## Install

### Homebrew

```sh
brew tap aakku106/tap
brew install --cask hotedge
```

Update later with:

```sh
brew upgrade --cask hotedge
```

### Manual download

1. Open the [latest release](https://github.com/aakku106/HotEdge/releases/latest) and
   download the `HotEdge-<version>.zip` asset.
2. Unzip it and drag **HotEdge** into your **Applications** folder.
3. Open HotEdge. Because releases are ad-hoc signed and not notarized, macOS may say it
   cannot verify the app or that it cannot check it for malware. Open
   **System Settings → Privacy & Security**, click **Open Anyway** next to HotEdge, then
   open HotEdge again and click **Open**.
4. HotEdge appears as a small trackpad icon in the **menu bar** at the top right of the
   screen. It has no Dock icon.

## First launch and Accessibility

On the first launch HotEdge opens its **Settings** window. To open Settings later, click
the HotEdge icon in the menu bar and choose **Settings…** (⌘,).

HotEdge can use the macOS **Accessibility** permission for two things:

- Replaying volume, brightness and mute as system key presses so macOS shows its native
  HUD.
- Sending media keys for Media edges and play/pause shortcuts.

To grant it, open **Settings → General → Permissions → Accessibility → Open System
Settings…**, then turn **HotEdge** on in **System Settings → Privacy & Security →
Accessibility**.

Without Accessibility, volume, brightness and mute fall back to HotEdge's own HUD and
direct level control, so those level gestures still work. Grant Accessibility when you want
the native macOS HUD and media-key shortcuts.

!!! tip "Menu bar icon hidden?"

    If **Show Menu Bar Icon** is off in **Settings → General**, reopen HotEdge from
    Finder, Launchpad or Spotlight. The app is still running and shows Settings again.

## Menu bar controls

Click the HotEdge icon in the menu bar to see:

- Live **volume** and **brightness** readouts.
- **Resume**, **Pause for 1 Hour** and **Pause Until Resumed** for all gestures.
- **Enabled** to turn gestures on or off without quitting.
- **Settings…** (⌘,) and **Quit HotEdge** (⌘Q).

**Pause for 1 Hour** ends automatically after an hour. Pause states are separate from
settings, so resuming restores your normal behavior immediately.

HotEdge turns on **Open at Login** by default, so it starts automatically when you log in.
Use **Settings → General → Startup & Menu Bar** to change **Open at Login** or **Show Menu
Bar Icon**. Opening at login needs the app to run from an app bundle.

## Upgrading from SwipePad or SlideSense

The first time HotEdge opens, it copies saved settings from SwipePad or SlideSense (SwipePad
first if both were used). Because HotEdge has a new bundle identifier, macOS asks for
Accessibility permission again after the switch. Production HotEdge never imports settings
from the XHotEdge developer build.

## Next steps

- [Learn the gestures](gestures.md) — the two-finger model, edge actions, double-taps and
  tap protection.
- [Configure Settings](settings.md) — every pane and option.
- [Privacy and permissions](privacy.md) — what HotEdge reads and what stays on your Mac.
- [Troubleshooting](troubleshooting.md) — fixes for common questions.
