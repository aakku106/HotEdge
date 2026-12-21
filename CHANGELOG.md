# Changelog

All notable changes to HotEdge are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Lineage and credits

HotEdge is the third fork in a chain of MIT-licensed trackpad apps. Every
release section below names the project and author responsible for its changes.

1. **SlideSense** — created by [shashvat1965](https://github.com/shashvat1965).
   Releases 0.1.0–0.1.3: the original app with trackpad edge volume and
   brightness, HUD, haptics, media strip, settings, tests and release tooling.
2. **SwipePad** — forked from SlideSense by
   [m-alixn](https://github.com/m-alixn) (formerly m-alixon). Releases
   1.0.0–1.0.1: Second Finger mode, top-edge seeking, the three-finger play/pause
   tap, a segmented macOS-style HUD and new icons, direction locks, media-key
   fixes and reliable trackpad reconnection after wake.
3. **HotEdge** — forked from SwipePad by
   [aakku106](https://github.com/aakku106). Release 0.0.1: fully offline app, new
   name and bundle id with settings migration, new logo and Liquid Glass
   styling, Homebrew cask releases, pause in chosen apps, menu-bar pause and the
   HUD/seek fixes listed below.

## [0.0.2] — 2026-12-22

*HotEdge fork — changes by [aakku106](https://github.com/aakku106).*

### Added

- **About HotEdge.** General now shows the app version, creator, MIT license,
  repository and manual update instructions.
- **Configurable typing tap protection.** **Settings → Feel → Tap Protection**
  now lets you adjust the post-keypress cooldown that suppresses accidental
  corner double-taps, edge-middle app launches, Media-edge play/pause and
  three-finger taps. The default is 1000 ms (1 second); the control ranges from 0 ms
  (disabled) to 1500 ms.
- **Native macOS volume, brightness and mute HUD by default.** Volume and
  brightness slides and corner mute now replay the same media-key events as the
  keyboard, so macOS applies the change and shows its own HUD, matching the
  system keys. It needs Accessibility, which HotEdge asks for whenever a level,
  mute or media gesture is enabled. Without permission, or if a key event
  cannot be built or posted, HotEdge automatically falls back to direct
  CoreAudio/DisplayServices writes and its own HUD — there is no extra setting
  to toggle. Precise Sliding and ⇧⌥ Fine Control use the native 1/64 key steps
  (⇧⌥ key modifiers), and the cached audio/brightness levels are refreshed
  after a native slide. Seek, media glyphs, messages and fallback states still
  use the custom HUD, which continues to follow the system appearance.
- **Music Behavior — automatic background music pausing.** **Settings → General →
  Music Behavior** opens an in-window subscreen with a master switch,
  independent **Pause for YouTube Playback** and **Pause for Any Browser Audio**
  toggles, **Selected Applications** triggers, and a **Music Sources** picker.
  While a YouTube video plays in Safari, Chrome, Arc, Brave, Edge, Vivaldi,
  Opera or Chromium (Firefox and unavailable sessions are skipped), or while a
  selected app opens or is in front, HotEdge pauses background music and
  resumes it only when every active trigger ends. **Pause for Any Browser
  Audio** skips YouTube detection and pauses whenever any supported browser
  outputs audio, resuming after browser audio stops; it is the default
  trigger when Music Behavior is enabled. The two browser toggles are
  mutually exclusive: turning either one on automatically turns the other
  off, while turning one off leaves the other unchanged.
  HotEdge remembers the exact app it paused and resumes only that app, never music
  you paused yourself; manually resuming music ends HotEdge's ownership. Music
  Sources can pause any detected media app (including Spotify and Music even when
  a browser holds the system Now Playing slot) or only a chosen list of apps.
  Detection and control are entirely local via Apple Events (macOS asks for
  **Automation** permission on first use), CoreAudio output observation, Now
  Playing and MediaRemote. Music Behavior is off by default.
- **Local developer test build.** `make dev` (or `./scripts/dev-app.sh`)
  builds `XHotEdge.app` with its own bundle id, stops running HotEdge, SwipePad
  and SlideSense, copies their latest settings into XHotEdge and opens Settings.
  XHotEdge is for local development and testing only — not for daily use. It
  always keeps its menu bar icon visible and never registers itself to open at
  login, even when copied settings say otherwise. Production HotEdge never
  imports or copies XHotEdge's settings, and the installed HotEdge app and its
  settings are left untouched.
- **Quit HotEdge from Settings.** Settings → General → Application now has a
  red **Quit HotEdge** button, so you can quit even when the menu bar icon is
  hidden. **Restore Defaults…** sits next to it in the same section.
- **Experimental trackpad configurator.** The new **Exp** tab shows a large
  interactive trackpad diagram. Select the left edge, right edge, top edge,
  bottom edge, any of the four corners or the three-finger tap to toggle it on
  or off, pick its action and see its gesture type. The selected region's
  related settings appear in its inspector, dimmed while the region is off,
  while the single global sensitivity slider sits outside the inspector in the
  tab header and applies to all edge slides, seeking and media swipes. Every
  edge and corner can now be enabled independently and assigned any action.
  Defaults preserve existing behaviour.
- **Configurable edge-middle double-tap app launches.** Double-tap the middle
  of any edge to open its assigned app, with one finger or with a second resting
  finger and no modifier required. Defaults are Top Middle → Finder, Bottom
  Middle → Music, Left Middle → Alacritty and Right Middle → Safari. The middle
  region excludes corners but spans the rest of the edge, and each edge has an
  independent app chooser and enable switch in **Settings → Media** and the
  **Exp** tab. An enabled middle app takes precedence over Media edge
  double-tap play/pause (which remains when the middle app switch is off), and
  the edge itself must be enabled. Launches show an "Opening …" HUD message and
  haptic confirmation, or "Couldn't Open …" when the app is missing or fails.
- **Configurable one-finger corner double-taps.** Double-tap any corner with
  one finger, with no second finger or modifier required. Each corner has an
  independent action picker and enabled switch in **Settings → Media**, the
  **Exp** tab and the trackpad map. Available actions are **Mute / Unmute**,
  **Lock Screen**, **Enable Low Power Mode** and **Show Desktop**; defaults are
  Top Left = Lock Screen, Top Right = Mute / Unmute, Bottom Left = Enable Low
  Power Mode and Bottom Right = Show Desktop. Corner taps are separate from
  two-finger edge gestures. Mute uses the volume HUD, Show Desktop shows a HUD
  confirmation, and Low Power Mode tries passwordless `sudo pmset` first or
  asks for administrator approval with a macOS prompt. Cross-corner, slow,
  moving or multi-finger taps do not trigger an action.
- **Any action on any edge.** Each of the four edges can be enabled or disabled
  independently and assigned **Volume**, **Brightness**, **Seek** or **Media**.
  Volume and Brightness slide along the edge's natural axis (left-to-right on
  the top and bottom edges increases; upward on the side edges increases). Seek
  and Media on the left and right edges advance upward and rewind downward.
  Seek on the top and bottom edges advances rightward and rewinds leftward;
  Media on the top and bottom edges skips to the next track leftward and the
  previous track rightward (Reverse Swipe flips it). Media edges skip on
  swipe, play/pause on double-tap and support Reverse Swipe. Defaults remain
  Left = Brightness, Right = Volume, Top = Seek and Bottom = Media.

### Changed

- **Updated the app icon and release preview.** Replaced the old gray-backed
  artwork with the transparent HotEdge logo, preserving the translucent hand.
- **Typing no longer triggers accidental tap gestures.** Corner double-taps,
  edge-middle app launches, Media-edge double-tap play/pause and the
  three-finger tap are ignored for 1 second (1000 ms) after the last key press by
  default, with the duration configurable in Settings, so hands
  brushing the trackpad while typing cannot switch apps or run actions.
  Two-finger edge slides still work during typing, and contacts held through
  the cooldown cannot become taps when it ends. The check reads only the time
  since the last key-down via CoreGraphics — no key logging, event tap or new
  permission.
- **Music Behavior uses less energy.** YouTube detection is event-driven:
  idle periods do no polling, no supported browser means no work, and when
  browser audio starts while music is playing HotEdge checks once (with a
  couple of short retries for Now Playing) and then relies on CoreAudio output
  events to know YouTube is still playing. Music resumes after a short browser
  silence grace period, so playback gaps between videos do not toggle music.
  **Pause for Any Browser Audio** skips YouTube detection entirely and drives
  the trigger directly from browser output events, with the same silence grace
  period. The legacy timer and fallback polling only run on systems without
  CoreAudio process observation.
- Settings uses HotEdge's glowing yellow-orange logo accent on buttons,
  active tabs, toggles, pickers and sliders. The titlebar tab strip is custom
  drawn so the active tab follows that accent while keeping the same window
  layout and fixed size. The HUD is unchanged.
- **Reorganized Settings into four focused tabs** instead of six sparse ones:
  - **Edges** groups the four edge action pickers, gesture area and
    sensitivity controls.
  - **Media** groups settings for edges assigned Media (Reverse Swipe and
    Tap to Play/Pause), an **Edge Middle Double-Taps** section with an app
    picker and enable switch for each of the four edges, a **Corner
    Double-Taps** section with an action picker and enable switch for each of
    the four corners, and a **Tap Gestures** section for the three-finger tap.
  - **Feel** groups sliding behavior, Tap Protection and Haptics.
  - **General** now holds Permissions, Paused Apps (moved from Apps), Startup &
    Menu Bar (Open at Login moved from Startup), and Application actions.
- Added an **Exp** (experiments) tab before Edges, and removed the redundant
  **Swap Sides** toggle from Edge Actions; the Left Edge and Right Edge pickers
  already cover swapping.
- **Settings migration for per-edge actions.** Existing `topScrubEnabled` and
  `mediaStripEnabled` values map onto the new top-edge and bottom-edge enabled
  flags, with the new keys winning when both are present. Older defaults map
  onto Left = Brightness, Right = Volume, Top = Seek and Bottom = Media.
- **Play/Pause targets the active app first.** Three-finger taps and Media
  double-taps now send play/pause to the active app's own media session
  (AppleScript for Music and Spotify, MediaRemote per-player for other apps) and
  fall back to the global media key when that app has no controllable session.
  This stops YouTube in a browser from accidentally toggling background music.

### Removed

- **HUD visibility setting.** The HUD is now always enabled. The former
  **Settings → Feel → HUD → Show HUD** toggle has been removed, and saved
  `showHUD` values are ignored. Volume, brightness and mute use Apple's native
  HUD when available and HotEdge's custom HUD remains active for fallback states
  and seek/media feedback.

- **HUD Appearance picker.** The HUD now always follows the macOS light/dark
  appearance and recolours itself live while visible when the system theme
  changes from Settings, Control Center or a Shortcut. Saved `appearance`
  values are ignored and are not written back.
- **One Finger and Two Finger modes and Required Modifier.** Every edge
  action — volume, brightness, seeking, media controls and scrolling/sliding
  gestures — now consistently requires two fingers: rest one finger on the
  trackpad and slide along an edge with the other. Finger-based and
  keyboard-based modifier requirements have been removed from Settings and the
  engine; **Shift + Option** is only used for Feel → Fine Control. The optional
  one-finger bottom media shortcut is gone too. Saved `requireModifier` and
  `mediaStripOneFinger` values are ignored when loading older settings and are
  not written back.
- **Flip Vertical Edges** has been removed from Settings (including every
  region in the Exp tab) and from the touch pipeline. Saved
  `flipVerticalEdges` values are ignored when loading older settings.
- **Quick Mute toggle and the old two-finger corner mute logic.** The original
  top-right Quick Mute switch and `MediaCommand.mute` path were removed in
  favour of one-finger corner actions. Saved `quickMuteEnabled` values migrate
  to `topRightCornerEnabled` (the new key wins when both exist) and are not
  written back.

### Fixed

- **Deadlock, leak and thread-safety hardening.** AppleScript helpers now drain
  stdout before waiting and discard stderr, so large browser tab/page output
  cannot deadlock gesture or Music Behavior work on a full pipe. Corner
  lock-screen/show-desktop symbols resolve once instead of leaking a framework
  handle per action, trackpad device lists and fallback devices follow Core
  Foundation ownership and are released on stop, and cached settings and
  audio/brightness levels are synchronized between the touch and main threads.
- **Wake and trackpad reliability.** Sleep/wake reconnect work now discards
  stale retries when a later wake notification starts a fresh reconnect cycle,
  and trackpad callback routing synchronizes handler changes so stop/restart
  operations cannot race a touch callback. Cached brightness refreshes once per
  touch sequence instead of repeatedly during one-finger contact.
- **Top-edge seeking now anchors strictly to the current playback position and
  relative finger movement.** Starting a scrub at any trackpad position keeps
  the playback anchor fetched for that gesture, and progress is calculated only
  from how far the finger has moved left or right from where the gesture began,
  preserving the existing sensitivity and clamping. An immediate position lookup
  no longer issues an unnecessary seek at the anchor before the finger moves,
  and a new scrub resets the previous gesture's seek throttle so it can seek
  immediately. Bug discovered and reported by **Aakku (Adarasha Gaihre)**;
  technical bug report and implementation instructions written by **ChatGPT**.

### Privacy

- **Local-only operation.** HotEdge makes no network connections and has no
  updater, analytics or accounts. Trackpad input is used only to recognise
  gestures and is not stored; settings stay in local user preferences.
- **Music Behavior data use.** Music Behavior is off by default. When enabled,
  YouTube detection can read the active tab's address and title through Apple
  Events in Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium.
  This information is used in memory for playback detection and is not saved
  or logged. Local audio and Now Playing information are used to manage music
  playback. Accessibility is used for media keys; Automation is used only for
  Music Behavior.
- **System APIs.** Lock Screen, Show Desktop and media information rely on
  undocumented macOS APIs that may change in future macOS releases.

## [0.0.1] — 2026-12-18

*HotEdge fork — changes by [aakku106](https://github.com/aakku106).*

### Added
- **Hide the menu bar icon.** Settings → General → Menu Bar has a **Show Menu
  Bar Icon** switch. When off, HotEdge keeps running without taking up menu bar
  space; opening HotEdge again from Finder, Spotlight or Launchpad shows
  Settings to turn it back on. Adapted from
  [imuhammadnadeem](https://github.com/imuhammadnadeem)'s
  [SlideSense PR #15](https://github.com/shashvat1965/slidesense/pull/15).
- **Menu-bar pause.** The menu bar menu now has **Resume**, **Pause for 1 Hour**
  and **Pause Until Resumed**. A timed pause ends automatically and its
  remaining time survives relaunching; the active option is checkmarked.
- **Pause in chosen apps.** Settings → Apps lets you pick games or drawing apps
  where HotEdge turns every gesture off automatically while that app is in
  front. Entries are stored by bundle identifier, survive relaunches and can be
  removed at any time.
- **Haptic feedback for every gesture.** Top-edge seeking ticks while you scrub
  and buzzes when you let go; play/pause, track skips and mute give a confirming
  buzz. Volume and brightness keep their step ticks, and all haptics follow the
  Haptics switch and Strength setting.
- The top-edge seek now shows a short **"Nothing playing"** HUD message when
  nothing is playing or macOS blocks the Now Playing lookup, instead of doing
  nothing.
- **Homebrew cask.** Releases can be installed with
  `brew tap aakku106/tap && brew install --cask hotedge`; the release workflow
  publishes `HotEdge-0.0.1.zip` and updates `Casks/hotedge.rb` in the tap
  automatically.
- A new HotEdge logo across the app icon, README and release preview, plus
  native Liquid Glass styling on macOS 26 and later.

### Fixed
- Disabling HotEdge in the middle of a slide now releases the frozen cursor
  immediately instead of leaving it hidden until the next gesture or relaunch.

### Changed
- **Renamed to HotEdge.** The app bundle is now `HotEdge.app` with bundle id
  `io.github.aakku106.hotedge`; Swift modules are `HotEdge` / `HotEdgeCore`.
  Existing SwipePad or SlideSense settings are migrated once on first launch
  (SwipePad wins if both exist); macOS will ask for Accessibility again because
  the bundle id changed.
- Fresh settings (and **Restore Defaults**) now use a narrower 5% edge width,
  1.1× sensitivity, Second Finger as the required modifier, light haptics,
  Tap to Play/Pause on, and Open at Login on.
- The HotEdge app is fully local and private: the GitHub update checker, its
  Startup settings, the `--update-check`/`--update-install` flags and their tests
  were removed. New versions are installed manually or via a package manager.
- `scripts/install.sh` builds and installs the app to `/Applications`
  (`INSTALL_DIR` overrides the destination).
- Prebuilt releases are arm64-only and require macOS 13 Ventura or later.

## [SwipePad 1.0.1] — 2026-12-17

*SwipePad fork — changes by [m-alixn](https://github.com/m-alixn) (formerly m-alixon).*

### Fixed
- The trackpad reconnects reliably after deep sleep, screen wake or unlock by
  retrying after 1.5 s, 5 s and 15 s instead of restarting only once.

### Changed
- A thank-you to shashvat1965 and SlideSense was added to the app and README.
- GitHub links were updated after the account moved from `m-alixon` to
  `m-alixn`.

## [SwipePad 1.0.0] — 2026-12-16

*SwipePad fork — changes by [m-alixn](https://github.com/m-alixn) (formerly m-alixon).*

### Added
- **Second Finger mode.** Rest one finger on the trackpad and slide with another
  so normal two-finger scrolling and swiping never change volume or brightness.
- **Top-edge seeking.** Slide sideways along the top edge to move backward or
  forward in the current song or video.
- **Three-finger tap.** Tap anywhere with three fingers to play or pause.
- Bottom-edge next/previous in Second Finger mode, plus an optional one-finger
  swipe on the very bottom edge.
- **New look.** A macOS-style segmented HUD and new app and menu-bar icons.
- Direction locks so normal swipes and scrolls are ignored.

### Changed
- Renamed to SwipePad with its own bundle id and update source.
- Media keys use FAST/REWIND the way Apple keyboards do.

## [0.1.3] — 2026-11-03

*SlideSense — changes by [shashvat1965](https://github.com/shashvat1965).*

### Added
- **Automatic updates.** SlideSense checks GitHub releases once a day (and on
  demand from Settings → Startup → *Check Now…*), downloads the archive,
  verifies it against the SHA-256 GitHub publishes, swaps the bundle in and
  relaunches. No Sparkle: it refuses to update a bundle whose signature has no
  team identifier, which an ad-hoc build never has.
- Settings → Startup tab: open at login, automatic update checks, version and a
  manual check.
- Settings → Media tab (was "Extras"), so the media controls are easier to find.

### Changed
- Accessibility is only requested while the media strip is enabled — volume and
  brightness never need it.

### Privacy
- The daily update check is the app's only network request: a GET to the public
  GitHub releases API. Nothing about the machine or the user is sent.

## [0.1.2] — 2026-11-03

*SlideSense — changes by [shashvat1965](https://github.com/shashvat1965).*

### Fixed
- The download was called *"damaged"* by Gatekeeper. Without a bundle signature
  the main executable only carries the linker's ad-hoc signature, which fails
  bundle verification ("code has no resources but signature indicates they must
  be present"), and macOS offers no way past it.
- The build script ad-hoc signs the bundle again (`codesign --sign -`), so the
  app is a valid — if unidentified — signature: Gatekeeper now shows the normal
  "Apple could not verify" prompt with an **Open** / *Open Anyway* path.
- Still no certificate, no Apple Developer account, no notarisation, no network.

## [0.1.1] — 2026-11-02

*SlideSense — changes by [shashvat1965](https://github.com/shashvat1965).*

### Changed
- The 1 Hz refresh timer is gone. Volume and mute now arrive as CoreAudio
  property callbacks, and brightness is read when a finger lands and when the
  menu opens. The app no longer wakes up while the pad is untouched.
  (`AppCoordinator` had a timer behind a README that promised "no polling" —
  that was a fair catch, and the code now matches the claim.)

### Planned
- Magic Mouse top-edge support
- Per-edge actions beyond brightness and volume
- Onboarding tour with a live trackpad map

## [0.1.0] — 2026-11-02

*SlideSense — created by [shashvat1965](https://github.com/shashvat1965).*

The first public release.

### Added
- Volume on the right trackpad edge and brightness on the left, driven by raw
  `MultitouchSupport` contacts rather than an event tap.
- On-screen display: a real Liquid Glass capsule on macOS 26, a frosted HUD on
  macOS 13–15, with a 1 s auto-hide.
- Haptic tick on every level step, with light/medium/strong strength.
- Precise sliding (quarter steps), plus ⇧⌥ fine control while sliding.
- Quick Mute by double-tapping the top-right corner.
- Media strip along the bottom edge: swipe to skip tracks, double-tap to play or
  pause.
- Cursor freeze, bottom-quarter-only mode, required modifier, swap sides, and a
  vertical-axis flip for trackpads that report it backwards.
- Menu bar item with live volume and brightness readouts and a deliberately
  short menu.
- Four-tab settings window: Edges, Feel, Extras, General.
- Open at login via `SMAppService`.
- `--diagnose` and `--dump-touches` diagnostics.

### Notes
- Volume uses CoreAudio, brightness uses the private `DisplayServices` framework
  with a key-event fallback, media commands are posted as system key events.
- Builds are unsigned; downloaded copies need one right-click → Open.

[0.0.2]: https://github.com/aakku106/HotEdge/releases/tag/v0.0.2
[0.0.1]: https://github.com/aakku106/HotEdge/releases/tag/v0.0.1
[SwipePad 1.0.1]: https://github.com/aakku106/HotEdge/commit/76ff252434d6bd065dc9c552ffc95a3c29e78306
[SwipePad 1.0.0]: https://github.com/aakku106/HotEdge/commit/80853dae7d3db8685884c104018f3e3e61d02d96
[0.1.3]: https://github.com/shashvat1965/slidesense/releases/tag/v0.1.3
[0.1.2]: https://github.com/shashvat1965/slidesense/releases/tag/v0.1.2
[0.1.1]: https://github.com/shashvat1965/slidesense/releases/tag/v0.1.1
[0.1.0]: https://github.com/shashvat1965/slidesense/releases/tag/v0.1.0
