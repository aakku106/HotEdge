---
description: "HotEdge is local-only: no network connections, analytics, accounts or telemetry. Learn which macOS permissions it uses and what stays on your Mac."
---
# Privacy and permissions

HotEdge works entirely on your Mac. The shipped app makes **no network connections** and has
no updater, analytics, telemetry or accounts. Nothing is sent anywhere.

## What HotEdge reads and stores

| Area | What happens |
| --- | --- |
| Trackpad input | Read only to recognize edge gestures, edge-middle and corner double-taps, and the three-finger tap. Not stored. |
| Settings | Stored as JSON in your user preferences on this Mac under `io.github.aakku106.hotedge.settings.v1`. Includes gesture choices, sensitivity, chosen apps and Music Behavior options. |
| Music Behavior | Off by default. When enabled, uses local audio activity, Now Playing information and Apple Events to detect browser playback and control music sources. Tab details are kept in memory only for the check and are not saved or logged. |
| Menu bar pause | Stored in preferences (`pausedUntilResumed` or `pausedUntil`) so an active pause can expire correctly. |
| Settings migration | The first time HotEdge runs, it copies settings once from SwipePad (`io.github.m-alixon.swipepad`) or SlideSense (`io.github.slidesense`). Malformed or missing data is skipped. Production HotEdge never imports or copies settings from the XHotEdge developer domain (`io.github.aakku106.xhotedge`). |

## Permissions

### Accessibility

Accessibility lets HotEdge replay volume, brightness and mute as system key presses so macOS
draws its native HUD, and lets it send media keys for Media edges and play/pause shortcuts.

Without Accessibility, volume, brightness and mute fall back to HotEdge's own HUD and direct
level control. You can grant or revoke it in **System Settings → Privacy & Security →
Accessibility**.

### Automation

Music Behavior and play/pause gestures use Apple Events. When you enable Music Behavior
and use its browser or media triggers, macOS asks for **Automation** permission. A
three-finger play/pause tap also sends an AppleScript play/pause command when Music or
Spotify is in front, even with Music Behavior off, so macOS may ask for **Automation** the
first time. HotEdge uses Apple Events to:

- Check supported browser tabs locally for YouTube playback. HotEdge only reads tab
  information for this check and does not pause or otherwise control browser playback.
- Play, pause or toggle playback in local media apps such as Music and Spotify.

Supported browsers are Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium;
Firefox is skipped. You can revoke Automation access in **System Settings → Privacy &
Security → Automation**.

### Administrator approval

**Enable Low Power Mode** (a corner action or an app action) tries passwordless
`sudo pmset` first and otherwise asks for administrator approval through a macOS prompt.
HotEdge does not store your password.

## Private macOS APIs

Some features use undocumented local system interfaces:

- **MultitouchSupport** for reading the built-in trackpad.
- **DisplayServices** for precise built-in display brightness, with key-event fallback.
- **MediaRemote** and local Now Playing data for reading and seeking media.
- **login.framework** (`SACLockScreenImmediate`) for Lock Screen.
- **CoreDock** notifications for Show Desktop.

These are used deliberately to stay local and private. A future macOS update could change
or stop one of them; that is a bug report, not a security issue. See the
[security policy](https://github.com/aakku106/HotEdge/blob/main/SECURITY.md) for what is in
scope when reporting a vulnerability.

## Removing your data

To reset settings, use **Settings → General → Application → Restore Defaults…**.

For a manual reset, quit HotEdge, then clear only its stored settings key and write an empty
JSON object so legacy SwipePad or SlideSense preferences are not imported again:

```sh
defaults delete io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1
defaults write io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1 -data 7b7d
```

These commands leave SwipePad and SlideSense preferences untouched.

To uninstall, turn off **Open at Login**, quit HotEdge, delete `/Applications/HotEdge.app`,
and optionally remove HotEdge's preferences with `defaults delete io.github.aakku106.hotedge`.
