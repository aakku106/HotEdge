# AGENTS.md

SwipePad is a macOS 13+ menu-bar app (`LSUIElement`, no Dock icon) that maps built-in
trackpad edge gestures to volume, brightness, media keys and seeking. SwiftPM package,
no third-party dependencies.

## Naming (read this first)

- Repo, product and bundle are **SwipePad**; the build script emits `SwipePad.app`
  (bundle id `io.github.m-alixon.swipepad`).
- Swift target/module names are still **SlideSense** / **SlideSenseCore**; tests are
  `SlideSenseCoreTests`, version type is `SlideSenseVersion`.
- Persisted identifiers still use the old `slidesense` name: UserDefaults key
  `io.github.slidesense.settings.v1`, notification names `io.github.slidesense.*`,
  window autosave name `SlideSenseSettingsWindow`, snapshot env var
  `SLIDESENSE_SNAPSHOT_DIR`. Do not rename without a migration; saved settings would reset.

## Commands

- Build: `swift build` (or `make build`)
- Test: `swift test` (or `make test`); focused:
  `swift test --filter SlideEngineTests` or
  `swift test --filter SlideEngineTests/testRightSlideSenseChangesVolume`
- Visual snapshots: `make snapshots` renders 2× PNGs for HUD and settings states into
  `Snapshots/` (gitignored) using `SLIDESENSE_SNAPSHOT_DIR` and a `--filter` on
  `HUDLayoutTests|SettingsWindowTests`. Review changed images before committing UI work.
- Bundle: `make app` → `./scripts/build-app.sh` builds release `SwipePad.app`, stamps the
  root `VERSION` file into `Info.plist`, and signs with a local `"SwipePad Local Signing"`
  cert when present, otherwise ad-hoc. `make run` builds and opens it; `make install`
  (or `./scripts/install.sh`) builds and copies it to `/Applications`. `INSTALL_DIR`
  overrides the destination. Works offline; no certificates required.
- Hardware diagnostics: `swift run SlideSense --dump-touches` (30 s of raw contacts),
  `--diagnose`, `--demo-hud`. The full app needs a real trackpad; `--dump-touches` prints
  normalized coords where y grows toward the screen.

## Test status

`swift test` passes: 59 tests, 3 skipped. The 3 skipped are opt-in snapshot tests gated on
`SLIDESENSE_SNAPSHOT_DIR`; `make snapshots` runs them and writes the PNGs to `Snapshots/`.

## Architecture

- `Sources/SlideSense/main.swift`: entrypoint only (CLI flags, then `AppDelegate`/`AppCoordinator`).
- `Sources/SlideSenseCore/Model/`: pure, testable logic — `SlideEngine` (consumes
  `TouchFrame`s and emits delegate events; no AppKit/I/O), `EdgeGeometry`, `Settings`
  (JSON in UserDefaults; forgiving decoding: missing keys default, unknown keys ignored).
  Add gesture tests to `SlideEngineTests` instead of testing by hand.
- `Sources/SlideSenseCore/Multitouch/`: `dlopen`s private `MultitouchSupport.framework`;
  hardcoded 96-byte `MTTouch` layout; normalized 0…1 coords with y toward the screen;
  `flipVertical` handles inverted pads.
- `Sources/SlideSenseCore/System/`: CoreAudio volume, private `DisplayServices` brightness
  (key-event fallback), private `MediaRemote` plus `/usr/bin/osascript` JXA for Now Playing
  read/seek, media keys via CGEvent, Accessibility, cursor freezing, `SMAppService` login
  item, haptics. **No networking**: the app is deliberately offline — do not add network
  calls, analytics or telemetry (the GitHub updater was removed).
- `Sources/SlideSenseCore/UI/`: HUD (`HUDMetrics`: 300×64, 16 segments, exact layout
  assertions), status item (`StatusItemDataSource` protocol), SwiftUI settings window
  (base content 540×515; `measuredHeight()` may grow if a tab needs more).
- `AppCoordinator` wires touch pipeline → engine → system controllers/UI. Touch callbacks
  arrive on the framework's touch thread; UI/audio work is hopped to main. Hardware/system
  access sits behind protocols or injection points (`LevelController`, `StatusItemDataSource`,
  `PermissionState`) so tests never touch real hardware or trigger permission prompts.

## Conventions and constraints

- Style: 4-space indent, `// MARK:` sections, doc comments on types, no force-unwraps on
  user-facing data, no third-party packages. Match native macOS look (system fonts/colors,
  no custom chrome).
- UI metrics are asserted by tests — change code and expectations together.
- `VERSION` drives the bundle version; keep `SlideSenseVersion.marketingFallback` in
  `Version.swift` in sync when bumping it.
- Accessibility is only needed for media keys; volume/brightness must keep working without
  it. Don't trigger permission prompts in tests.
- `CONTRIBUTING.md` has the style/PR rules and current UI numbers; some links still point
  at the upstream SlideSense project. CI/release workflows build and package `SwipePad.app`.
- Everything (build, tests, bundle, icon script) runs locally with no network access; keep
  it that way (no SwiftPM dependencies, no update checker, no telemetry).
