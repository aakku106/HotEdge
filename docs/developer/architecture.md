---
description: "Technical overview of HotEdge's Swift architecture: touch pipeline, slide engine, system controllers, settings, HUD and app coordinator."
---
# Architecture

HotEdge is split into pure gesture logic, a thin hardware layer, system integrations, UI
and an app coordinator that wires everything together. The shipped app makes no network
calls and uses no third-party Swift packages.

## Runtime flow

```
TrackpadMonitor (touch thread)
  └─ TouchFrame ─▶ SlideEngine (pure) ─▶ delegate events
                                           └─▶ AppCoordinator (main thread)
                                                 ├─▶ LevelController / MediaKeySending / HUD
                                                 ├─▶ NowPlayingController / MusicSession
                                                 └─▶ SystemActionPerforming / ApplicationLaunching
NSWorkspace notifications ─▶ AppCoordinator
  ├─▶ pause state (frontmost paused app, timed/manual pause)
  └─▶ MusicBehaviorController (activation, launch, termination, settings)
```

Touch callbacks arrive on the framework's touch thread; UI, audio and system work is hopped
to the main thread. The app coordinator publishes immutable configuration snapshots to the
engine and drops in-flight gestures when the app pauses.

## Source layout

### `Sources/HotEdge/main.swift`

Entrypoint only: handles CLI flags (`--dump-touches`, `--diagnose`, `--demo-hud`) and then
starts `AppDelegate` / `AppCoordinator`.

### `Sources/HotEdgeCore/Model/`

Pure, testable logic with no AppKit or I/O.

- **`SlideEngine`** consumes `TouchFrame`s and emits delegate events. Every edge slide or
  swipe uses the unified two-finger model: one finger on an enabled edge and one still
  hold finger away from the edges. Shift + Option is the only keyboard modifier, used for
  fine control. Middle-edge and corner double-taps and the three-finger tap are handled
  alongside edge gestures, with typing tap protection suppressing taps.
- **`SystemHUDStepper`** turns a level slide into net volume/brightness key presses so
  macOS draws its native HUD. Normal steps are 1/16 of the range; fine steps are 1/64.
- **`EdgeGeometry`** maps normalized trackpad contacts to edge, middle and corner regions.
- **`Settings` / `SettingsStore`** persist JSON in UserDefaults under
  `io.github.aakku106.hotedge.settings.v1` and post
  `io.github.aakku106.hotedge.settingsDidChange`. Decoding is forgiving: missing keys use
  defaults, unknown keys are ignored, malformed paused-app entries are skipped and
  malformed middle-app entries fall back to defaults. Legacy keys map onto the unified
  edge/corner settings, and the store migrates settings once from SwipePad first, then
  SlideSense, using the shared old key `io.github.slidesense.settings.v1`. Production
  HotEdge never imports the XHotEdge domain.

### `Sources/HotEdgeCore/Multitouch/`

`TrackpadMonitor` dynamically loads the private `MultitouchSupport.framework` with `dlopen`
and maps contacts using a hardcoded 96-byte `MTTouch` layout. Coordinates are normalized
0…1 with y growing toward the screen. The coordinator reconnects the device after wake and
unlock because the framework device handle does not survive sleep.

### `Sources/HotEdgeCore/System/`

- CoreAudio volume and mute (`AudioController`), private `DisplayServices` brightness with
  a key-event fallback (`BrightnessController`).
- Private `MediaRemote` plus `/usr/bin/osascript` JXA for Now Playing read/seek
  (`NowPlayingController`); media keys via CoreGraphics events with Shift + Option fine
  flags (`MediaKeyController`).
- Accessibility permission and post-event capability checks, cursor freezing, haptics,
  `SMAppService` login item.
- Corner actions (`SystemActionController`): Lock Screen via `SACLockScreenImmediate` in
  private `login.framework`, Show Desktop via `CoreDockSendNotification`, and Low Power
  Mode via `pmset` using passwordless `sudo -n` or an administrator prompt.
- Middle-edge app launches through `ApplicationLaunching` (`ApplicationLaunchController` in
  production), which opens the bundle via `NSWorkspace`.
- **Music Behavior** (`MusicBehaviorController`) pauses and resumes owned media sessions
  with trigger-episode tracking and manual-override protection. It coordinates
  `SystemMusicSessionController` (local Now Playing plus Music/Spotify AppleScript and
  MediaRemote commands), `YouTubePlaybackDetector` (local browser-tab checks via Apple
  Events for Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium; Firefox is
  skipped) and `AudioPlaybackActivityObserver` (CoreAudio process output events). With Any
  Browser Audio enabled, the detector is skipped and browser output drives the trigger and
  its short silence grace period. No repeating poll timer runs while browser playback
  triggers; systems without CoreAudio process objects keep the legacy polling fallback only
  for YouTube mode.

### `Sources/HotEdgeCore/UI/`

- **HUD**: `HUDMetrics` defines a 300×64 panel with 16 segments and exact layout
  assertions (bar at `(70, 30, 208 × 4)`). The HUD always follows the system appearance and
  recolors live via `viewDidChangeEffectiveAppearance`; there is no HUD appearance setting.
  It draws seek progress, media glyphs, messages and the custom level fallback when the
  native macOS HUD is unavailable.
- **Status item**: `StatusItemController` uses the `StatusItemDataSource` protocol for live
  volume/brightness readouts and pause/enable/Settings/Quit menu items. Hiding the menu bar
  icon keeps the app running; reopening the app shows Settings.
- **Settings window**: a SwiftUI sidebar + detail window hosted in
  `SettingsWindowController`, styled after macOS System Settings. The sidebar groups
  **Trackpad**, **Edges**, **Corners** and **Media** under Gestures and **Behavior** and
  **General** under App, with a search field that filters panes, and the detail pane shows
  a large title and subtitle above a grouped form. General pushes the **Music Behavior**
  subscreen in the same window with a back chevron beside the title. The window is 740 pt
  wide (232 pt sidebar + 508 pt detail pane), matching System Settings, and fills the
  available screen height minus a 1 pt inset like System Settings; long General content,
  paused-app lists and short-screen Trackpad content scroll inside the fixed detail pane.
  The sidebar material extends under
  the titlebar via a full-size content view. Shared `AppIcon` / `MiddleAppPicker` helpers back the middle-app
  controls in the Media and Trackpad panes, and the Trackpad pane hosts the interactive
  `TrackpadConfiguratorView`. See [Settings flow](settings-flow.md) for the sidebar search
  and pane-selection sequence.

## Coordination and testability

`AppCoordinator` wires the touch pipeline to the engine and system controllers, watches
`NSWorkspace` activation/launch/termination notifications, applies the menu-bar pause
(`pausedUntilResumed` / `pausedUntil`, with a one-shot expiry timer), pauses in frontmost
apps listed in `Settings.pausedApps`, and drives `MusicBehaviorController`. See
[Pause flow](pause-flow.md) for the pause sequence.

Hardware and system access sit behind protocols or injection points so tests never touch
real hardware or trigger permission prompts: `LevelController`, `StatusItemDataSource`,
`SystemActionPerforming`, `ApplicationLaunching`, `MediaKeySending`, `PermissionState`,
`MusicSessionControlling`, `YouTubePlaybackDetecting`, `KeyboardActivity` and
`systemHUDAvailability`.

Volume, brightness and mute use the native macOS HUD by default when key events can be
posted: keys go through `MediaKeySending` instead of direct CoreAudio/DisplayServices
writes, levels refresh after the slide, and any unavailable permission or failed event
construction falls back to direct writes plus the custom HUD. Corner actions and
middle-edge app launches show HUD/haptic feedback.

## Persisted identifiers and conventions

- Production bundle id: `io.github.aakku106.hotedge`; developer test build:
  `io.github.aakku106.xhotedge` (gitignored, local testing only).
- Settings key: `io.github.aakku106.hotedge.settings.v1`.
- Settings change notification: `io.github.aakku106.hotedge.settingsDidChange`.
- Settings window autosave name: `HotEdgeSettingsWindow`.
- Snapshot output env var: `HOTEDGE_SNAPSHOT_DIR`.
- Style: 4-space indent, `// MARK:` sections, doc comments on types, no force-unwraps on
  user-facing data, native macOS look and no custom chrome.

See [Testing](testing.md) and [Debugging](debugging.md) for the verification workflow.
