# AGENTS.md

HotEdge is a macOS 13+ menu-bar app (`LSUIElement`, no Dock icon) that maps built-in
trackpad edge gestures to volume, brightness, media keys and seeking. SwiftPM package,
no third-party dependencies.

## Naming (read this first)

- Repo, product and bundle are **HotEdge**; the build script emits `HotEdge.app`
  (bundle id `io.github.aakku106.hotedge`).
- Swift target/module names are **HotEdge** / **HotEdgeCore**; tests are
  `HotEdgeCoreTests`, version type is `HotEdgeVersion`.
- Persisted identifiers use `io.github.aakku106.hotedge.*`: UserDefaults key
  `io.github.aakku106.hotedge.settings.v1`, notification
  `io.github.aakku106.hotedge.settingsDidChange`, window autosave name
  `HotEdgeSettingsWindow`, snapshot env var `HOTEDGE_SNAPSHOT_DIR`.
  `SettingsStore` migrates old settings once from both predecessor domains —
  `io.github.m-alixon.swipepad` (SwipePad) first, then `io.github.slidesense`
  (SlideSense) — under the shared old key `io.github.slidesense.settings.v1`,
  skipping malformed or missing data. Production HotEdge must never import or
  copy settings from the XHotEdge developer domain (`io.github.aakku106.xhotedge`).
  Changing persisted keys again needs another migration or saved settings reset.

## Commands

- Build: `swift build` (or `make build`)
- Test: `swift test` (or `make test`); focused:
  `swift test --filter SlideEngineTests` or
  `swift test --filter SlideEngineTests/testRightHotEdgeChangesVolume`
- Visual snapshots: `make snapshots` renders 2× PNGs for HUD and settings states into
  `Snapshots/` (gitignored) using `HOTEDGE_SNAPSHOT_DIR` and a `--filter` on
  `HUDLayoutTests|SettingsWindowTests`. Review changed images before committing UI work.
- Bundle: `make app` → `./scripts/build-app.sh` builds release `HotEdge.app`, stamps the
  root `VERSION` file into `Info.plist`, and signs with a local `"HotEdge Local Signing"`
  cert when present, otherwise a local Apple Development/Developer ID identity when
  available, otherwise ad-hoc. Stable signing keeps Accessibility permission across
  rebuilds; ad-hoc resets it every time. `make run` builds and opens it; `make install`
  (or `./scripts/install.sh`) builds and copies it to `/Applications`. `INSTALL_DIR`
  overrides the destination. No certificates required.
- Hardware diagnostics: `swift run HotEdge --dump-touches` (30 s of raw contacts),
  `--diagnose`, `--demo-hud`. The full app needs a real trackpad; `--dump-touches` prints
  normalized coords where y grows toward the screen.
- Docs site: `make docs-serve` (preview at http://127.0.0.1:8000/) and
  `make docs-build` (`mkdocs build --strict`). Both bootstrap the ignored `.venv-docs/`
  from `requirements-docs.txt` on first use. Run `make docs-build` after changing docs,
  screenshots or `mkdocs.yml`.
- Dev test build: `make dev` or `./scripts/dev-app.sh [--debug]` builds
  `XHotEdge.app` with bundle id `io.github.aakku106.xhotedge` (local
  development/testing only — not for daily use; may have breaking changes or
  serious bugs). It quits running XHotEdge/HotEdge/SwipePad/SlideSense, copies
  their settings into XHotEdge and opens Settings. `XHotEdge.app` is gitignored.
  XHotEdge always keeps its menu bar icon visible and never registers at login
  (`SettingsStore` forces both values; `LoginItem` also skips the dev bundle).
  Production HotEdge never copies XHotEdge's settings.

## Test status

`swift test` passes: 346 tests, 5 skipped. The 5 skipped are opt-in snapshot tests gated on
`HOTEDGE_SNAPSHOT_DIR`; `make snapshots` runs them and writes the PNGs to `Snapshots/`.

## Architecture

- `Sources/HotEdge/main.swift`: entrypoint only (CLI flags, then `AppDelegate`/`AppCoordinator`).
- `Sources/HotEdgeCore/Model/`: pure, testable logic — `SlideEngine` (consumes
  `TouchFrame`s and emits delegate events; no AppKit/I/O), `SystemHUDStepper` (turns a
  slide into net volume/brightness key presses, 1/16 normally and 1/64 with fine flags),
  `EdgeGeometry`, `Settings`
  (JSON in UserDefaults; forgiving decoding: missing keys default, unknown keys ignored,
  malformed paused-app entries skipped, malformed middle-app entries fall back to their
  defaults). Every edge slide/swipe gesture uses the unified two-finger model: one finger
  on an enabled edge and one still hold finger away from the edges; keyboard modifiers are
  only Shift + Option for fine control. `Settings` stores an independent `EdgeAction`
  (`volume`/`brightness`/`seek`/`media`) and enabled flag for each of the four edges, plus
  an independent `CornerAction` (`mute`/`lockScreen`/`lowPowerMode`/`showDesktop`) and
  enabled flag for each corner (defaults: Top Left = Lock Screen, Top Right = Mute /
  Unmute, Bottom Left = Enable Low Power Mode, Bottom Right = Show Desktop), plus an
  independent `EdgeMiddleApp` and enabled flag for each edge's middle double-tap
  (defaults: Top Middle = Finder, Bottom Middle = Music, Left Middle = Alacritty, Right
  Middle = Safari). One-finger corner double-taps and edge-middle app double-taps are
  separate from two-finger edge gestures; middle double-taps work with one or two fingers
  and exclude corners and ignore `bottomQuarterOnly`. All tap gestures (corner and
  edge-middle double-taps and the three-finger tap) are suppressed for a configurable
  cooldown (1 second / 1000 ms by default) after a key press using
  `KeyboardActivity` (CoreGraphics
  `secondsSinceLastEventType`, no event tap or permission); two-finger edge slides still
  work, and contacts held through typing are ineligible for taps until they lift. Legacy
  `topScrubEnabled`/`mediaStripEnabled` map
  onto the top/bottom enabled flags, legacy `quickMuteEnabled` maps onto
  `topRightCornerEnabled` (new key wins), and the removed `flipVerticalEdges`,
  `requireModifier`, `mediaStripOneFinger`, `tapToPlayEnabled` and `appearance` keys are
  ignored. Music Behavior
  settings use forgiving decoding too: `musicBehaviorEnabled` defaults false
  (opt-in, so a fresh install never triggers the Automation permission
  prompt), `musicTriggerAppsEnabled` defaults true,
  `musicAnyBrowserAudioEnabled` defaults true (when on, pauses for any
  supported browser audio and skips YouTube detection) and
  `musicYouTubePauseEnabled` defaults false — the two browser toggles are
  mutually exclusive: enabling either one through the `SettingsStore` setter
  disables the other, toggling one off leaves the other unchanged, and
  settings persisted with both on load normalized to Any Browser Audio (the
  pre-exclusivity runtime precedence). `musicTriggerApps`
  defaults empty, `musicSourceMode` defaults to `.anyDetected`,
  and `musicSourceApps` defaults to Spotify and Music; malformed entries are
  skipped. Add gesture tests to `SlideEngineTests` instead of testing by hand.
- `Sources/HotEdgeCore/Multitouch/`: `dlopen`s private `MultitouchSupport.framework`;
  hardcoded 96-byte `MTTouch` layout; normalized 0…1 coords with y toward the screen.
- `Sources/HotEdgeCore/System/`: CoreAudio volume, private `DisplayServices` brightness
  (key-event fallback), private `MediaRemote` plus `/usr/bin/osascript` JXA for Now Playing
  read/seek, media keys via CGEvent (including volume, brightness and mute keys with
  Shift+Option fine-step flags), Accessibility plus post-event capability, cursor freezing,
  `SMAppService` login item, haptics. Corner actions also live here: Lock Screen via
  `SACLockScreenImmediate` in private `login.framework`, Show Desktop via
  `CoreDockSendNotification`, and Low
  Power Mode via `/usr/bin/pmset -a lowpowermode 1` using passwordless `sudo -n` or an
  administrator-privilege `/usr/bin/osascript` prompt. Middle-edge app launches go through
  `ApplicationLaunching` (`ApplicationLaunchController` in production), which opens the
  bundle via `NSWorkspace`. Music Behavior lives here too: `MusicBehaviorController`
  pauses/resumes owned media sessions with trigger-episode tracking and manual-override
  protection, `SystemMusicSessionController` reads the local Now Playing session plus
  candidate music apps and sends targeted AppleScript/MediaRemote commands,
  `YouTubePlaybackDetector` checks supported browser tabs locally (Safari, Chrome, Arc,
  Brave, Edge, Vivaldi, Opera, Chromium; Firefox skipped) via Apple Events with Now
  Playing fallback, and `AudioPlaybackActivityObserver` watches CoreAudio process
  output events so YouTube detection is a one-shot check when browser/music audio
  starts; browser output keeps the trigger alive and music resumes after a short
  silence grace period. With `musicAnyBrowserAudioEnabled`, the detector is
  skipped and browser output events directly drive the same trigger and grace
  period (systems without CoreAudio process objects keep the legacy
  periodic-polling fallback only for `musicYouTubePauseEnabled`; Any Browser
  Audio needs the observer and stays dormant there). No repeating
  poll timer runs while browser playback triggers, and `NowPlayingController`
  supplies playback state. `scripts/build-app.sh`
  writes `NSAppleEventsUsageDescription` for the macOS Automation prompt. **No networking
  in the app**: HotEdge is deliberately local and private — do not add network calls,
  analytics or telemetry (the GitHub updater was removed).
- `Sources/HotEdgeCore/UI/`: HUD (`HUDMetrics`: 300×64, 16 segments, exact layout
  assertions; always inherits the system appearance and recolours live via
  `viewDidChangeEffectiveAppearance`, with no HUD appearance setting; shows seek, media
  glyphs, messages and level fallback while the native macOS HUD handles volume,
  brightness and mute when available), status item
  (`StatusItemDataSource` protocol; `Settings.showMenuBarIcon`
  hides the item with `NSStatusItem.isVisible` while the app keeps running, and
  `AppDelegate.applicationShouldHandleReopen` routes reopening the app to Settings),
  SwiftUI settings window in a System Settings-style sidebar + detail layout (base content
  760×515: a 220 pt sidebar grouped under Gestures and App with colored icon rows and a
  pane search field, plus a 540 pt detail pane with a large title and subtitle;
  `measuredHeight()` measures every Trackpad region across every edge action and every
  corner action, plus the General Music Behavior subscreen in its default and
  selected-sources layouts, and may grow if a pane needs more, capped at 720 pt so long
  General content and paused-app lists scroll instead of stretching the window. The panes
  are **Trackpad**, **Edges**, **Corners**, **Media**, **Behavior** and **General**.
  General includes an **About HotEdge** section with version, creator, license, repository
  and manual update links. The General pane has a **Music Behavior** row that pushes the
  Music Behavior form inside the same window (`showMusicBehavior()`), with a compact back
  chevron beside the title when shown; switching panes returns to the pane root. The Media
  pane has an **Edge Middle Double-Taps** list with an app chooser and enable switch per
  edge and a **Tap Gestures** section for the three-finger tap, while the Corners pane has
  a **Corner Double-Taps** section with an action picker and enable switch per corner. The
  shared `AppIcon`/`MiddleAppPicker` helpers back the middle-app controls in the Media and
  Trackpad panes.
- `docs/developer/pause-flow.md` has the frontmost-app/menu-bar pause sequence.
- `docs/developer/settings-flow.md` has the sidebar search and pane-selection sequence.
- `AppCoordinator` wires touch pipeline → engine → system controllers/UI. Touch callbacks
  arrive on the framework's touch thread; UI/audio work is hopped to main. It also watches
  `NSWorkspace.didActivateApplicationNotification` and sets `EngineConfiguration.paused`
  while the frontmost app is in `Settings.pausedApps` or the menu-bar pause is active
  (`pausedUntilResumed` / `pausedUntil`, with a one-shot timer to expire the timed pause),
  dropping gestures and releasing the frozen cursor. It also forwards app activation,
  launch and termination notifications and settings changes to `MusicBehaviorController`
  (`handleApplicationDidActivate/Launch/Terminate`, internal so tests can drive the wiring
  without starting the touch monitor), and targets play/pause at the active app's media
  session before falling back to the global media key. Corner actions route through
  `SystemActionPerforming` (`SystemActionController` in production) and middle-edge app
  launches route through `ApplicationLaunching` (`ApplicationLaunchController` in
  production); both show HUD/haptic feedback. Volume/brightness slides and mute use the
  native macOS HUD by default when key events can be posted: keys go
  through `MediaKeySending` instead of direct CoreAudio/DisplayServices writes, levels are
  refreshed after the slide, and any unavailable permission or failed event construction
  falls back to direct writes plus the custom HUD. Hardware/system access sits behind
  protocols or injection points (`LevelController`, `StatusItemDataSource`,
  `SystemActionPerforming`, `ApplicationLaunching`, `MediaKeySending`, `PermissionState`,
  `MusicSessionControlling`, `YouTubePlaybackDetecting`, `KeyboardActivity`,
  `systemHUDAvailability`) so tests never touch real hardware or trigger permission prompts.

## Conventions and constraints

- Style: 4-space indent, `// MARK:` sections, doc comments on types, no force-unwraps on
  user-facing data, no third-party packages. Match native macOS look (system fonts/colors,
  no custom chrome).
- UI metrics are asserted by tests — change code and expectations together.
- `VERSION` drives the bundle version; keep `HotEdgeVersion.marketingFallback` in
  `Version.swift` in sync when bumping it.
- Accessibility is needed for media keys and for the native HUD replayed by volume,
  brightness and mute; those must keep working without it via direct writes and the custom
  HUD. Music Behavior is opt-in; its browser/media control and targeted play/pause on
  Music and Spotify use Apple Events (Automation), described by
  `NSAppleEventsUsageDescription` in `scripts/build-app.sh`. Don't trigger Accessibility
  or Automation permission prompts in tests.
- Documentation lives in `docs/`: `docs/user/` for end-user guides, `docs/developer/` for
  contributor guides, `docs/screenshots/` for app screenshots and `docs/assets/` for site
  assets. The Material for MkDocs site is configured in `mkdocs.yml` (custom brand
  palette, local system fonts, no external font/CDN requests) and built from `docs/`
  with `make docs-build`. Keep new pages in the `mkdocs.yml` nav; strict builds must
  stay warning-free. GitHub Pages is configured for **Source: GitHub Actions**;
  `.github/workflows/docs.yml` builds on docs PRs and deploys from `main` (or manual
  dispatch). `CONTRIBUTING.md` has the style/PR rules and current UI numbers.
  `.github/workflows/ci.yml` runs build/tests/signature checks on pull requests (and
  manual dispatch) only — not every push. `release.yml` runs on `v*` tags (or manual
  dispatch), tests, publishes `HotEdge.app` as a GitHub release, and updates
  `Casks/hotedge.rb` in `aakku106/homebrew-tap` with `scripts/update-homebrew-cask.sh`.
  That step needs the `HOMEBREW_TAP_TOKEN` repository secret with write access to the
  tap. The prebuilt release is arm64-only (`macos-26` runner), which the cask declares
  via `depends_on arch: :arm64`.
- The shipped app must stay fully local and private: no network calls, update checker,
  analytics or telemetry. This applies to the app/binary, not development or
  distribution — git, GitHub, tooling checks and Homebrew/release downloads can use
  the network normally. Keep the package free of third-party Swift dependencies.

<!-- gortex:communities:start -->

## Community Skills

| Area                                           | Description | Explore                                               |
| ---------------------------------------------- | ----------- | ----------------------------------------------------- |
| Hotedgecoretests 3 Dirs                        | 116 symbols | `analyze(operation:"communities", id:"community-4")`  |
| Hotedgecore Ui 1 Dirs Settingswindowcontroller | 98 symbols  | `analyze(operation:"communities", id:"community-27")` |
| Hotedgecore Ui 1 Dirs Hudview                  | 94 symbols  | `analyze(operation:"communities", id:"community-14")` |
| Hotedgecore Model 2 Dirs Slideengine           | 88 symbols  | `analyze(operation:"communities", id:"community-28")` |
| Hotedgecore 2 Dirs                             | 80 symbols  | `analyze(operation:"communities", id:"community-2")`  |
| Hotedgecore Multitouch                         | 72 symbols  | `analyze(operation:"communities", id:"community-6")`  |
| Hotedgecore System 1 Dirs Frame                | 72 symbols  | `analyze(operation:"communities", id:"community-19")` |
| Hotedgecore 3 Dirs                             | 68 symbols  | `analyze(operation:"communities", id:"community-29")` |
| Hotedgecore Ui Statusitemcontroller            | 62 symbols  | `analyze(operation:"communities", id:"community-18")` |
| Hotedgecore Begin                              | 52 symbols  | `analyze(operation:"communities", id:"community-5")`  |
| Hotedgecore System Audiocontroller             | 49 symbols  | `analyze(operation:"communities", id:"community-7")`  |
| Hotedgecore Settingstabcontent                 | 45 symbols  | `analyze(operation:"communities", id:"community-0")`  |
| Hotedgecore Hudcontroller                      | 36 symbols  | `analyze(operation:"communities", id:"community-13")` |
| Hotedgecoretests Laidout                       | 35 symbols  | `analyze(operation:"communities", id:"community-25")` |
| Hotedgecoretests Items                         | 34 symbols  | `analyze(operation:"communities", id:"community-30")` |
| Hotedgecore System 1 Dirs Brightnesscontroller | 31 symbols  | `analyze(operation:"communities", id:"community-8")`  |
| Hotedgecore System 1 Dirs Stubaudio            | 26 symbols  | `analyze(operation:"communities", id:"community-22")` |
| Hotedgecore Ui 1 Dirs Stubhud                  | 24 symbols  | `analyze(operation:"communities", id:"community-21")` |
| Hotedgecore Start                              | 23 symbols  | `analyze(operation:"communities", id:"community-1")`  |
| Hotedgecore Withoutanimations                  | 21 symbols  | `analyze(operation:"communities", id:"community-15")` |

<!-- gortex:communities:end -->
