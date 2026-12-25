---
description: "Set up HotEdge Music Behavior to pause background music while YouTube or browser audio plays and resume only the music HotEdge paused on macOS."
---
# Music Behavior

Music Behavior automatically pauses background music while a trigger is active, then
resumes only the music HotEdge paused. It is **off by default**, so a fresh install never
asks for extra permissions.

![Settings — Music Behavior screen](../screenshots/settings-music-behavior.png){ .screenshot width="340" height="409" }

Open it from **Settings → General → Music Behavior** (the row shows **Automatic Music
Pausing**) and turn on **Enable Music Behavior**. The back chevron beside the Music
Behavior title returns to General.

!!! info "Automation permission"

    Browser checks, media control and targeted play/pause on Music and Spotify use Apple
    Events. macOS asks for **Automation** permission the first time; you can revoke it later
    in **System Settings → Privacy & Security → Automation**. None of this data is sent
    anywhere.

## Browser playback triggers

Music Behavior has two browser triggers. They are mutually exclusive:

- **Pause for Any Browser Audio** is on by default once Music Behavior is enabled. It pauses
  background music whenever a supported browser outputs audio, then resumes after browser
  audio stops. It skips YouTube tab checks entirely.
- **Pause for YouTube Playback** pauses background music while a YouTube video plays in a
  supported browser. It checks browser tabs locally through Apple Events, with a Now Playing
  fallback for supported players.

Supported browsers are **Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium**.
Firefox is ignored.

Turning one browser trigger on turns the other off. Turning one off does not turn the other
back on. If settings from an older version have both on, HotEdge loads with **Pause for Any
Browser Audio** active, matching its previous precedence.

## Selected application triggers

Turn on **Pause for Selected Applications** and use **Add App…** to choose apps that
should pause your music. HotEdge pauses when one of those apps opens or becomes active, and
resumes when another app activates or the trigger app quits. The list is empty by default.

## Music sources

**Pause Music From** decides which background music HotEdge may pause:

- **Any Detected Media App** (default) pauses whichever media app is detected playing,
  except the browser or app that triggered the pause.
- **Selected Music Apps** pauses only the listed apps. Spotify and Music are included by
  default; add others with **Add Music App…**. If the list is empty, nothing is paused.

## How it behaves

- HotEdge resumes only the music **it paused itself**. Music you paused manually is left
  alone.
- If you manually resume or start music during a trigger, HotEdge respects that rather than
  fighting you.
- After browser audio stops, HotEdge waits a short silence grace period (about two seconds)
  before resuming the music it owns.
- Browser audio detection relies on CoreAudio process output events. On systems where those
  events are unavailable, **Pause for Any Browser Audio** stays dormant; **Pause for YouTube
  Playback** keeps its legacy polling fallback.
- Music Behavior is local and never makes network calls. Tab details are read only to check
  whether YouTube is playing and are kept in memory for that check; they are not saved or
  logged.

For permission details, see [Privacy and permissions](privacy.md). For setup problems, see
[Troubleshooting](troubleshooting.md#music-behavior-is-not-pausing-or-resuming).
