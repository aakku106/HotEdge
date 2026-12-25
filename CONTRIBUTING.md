# Contributing to HotEdge

Thanks for taking a look. Bug reports, edge-case trackpad data and pull requests
are all welcome.

## Good first issues

- Magic Mouse support: `TrackpadMonitor` already enumerates every multitouch
  device; the missing piece is choosing the right edge geometry per device.
- Copy review of the settings footnotes and the README.

## Project rule: the app is fully local

The HotEdge app itself must not make network calls. No analytics, telemetry,
update checks, cloud services or accounts; everything the app does runs locally
and privately. Changes that add networking to the app will be rejected.

This rule is about the shipped app, not development or distribution. Git,
GitHub, Xcode/Swift tooling checks and future distribution such as Homebrew can
use the network normally. The app itself builds with only macOS and the Swift
toolchain, with no third-party Swift packages.

## Getting set up

```bash
git clone git@github.com:aakku106/HotEdge.git
cd HotEdge
swift build          # or: make build
make test            # gesture engine, HUD, settings, music behavior, menu
make run             # builds HotEdge.app and opens it
./scripts/install.sh # builds and installs to /Applications
```

You need macOS 13 or later and a Swift 6 toolchain (Xcode 16+ is easiest). There
are no third-party dependencies.

`make app` assembles `HotEdge.app` in the repository root. It signs with a
local `"HotEdge Local Signing"` certificate when one exists, otherwise with an
available Apple Development or Developer ID Application identity so macOS keeps
Accessibility permission across rebuilds. With no identity at all it falls back
to ad-hoc signing, where every rebuild changes the signature and macOS asks for
Accessibility again — that is expected, not a bug.

## How the code is organised

```
Sources/HotEdgeCore/
  Model/       Settings, edge geometry, SlideEngine, SystemHUDStepper (pure, fully unit-tested)
  Multitouch/  dlopen bindings for MultitouchSupport + TrackpadMonitor
  System/      CoreAudio, DisplayServices, media keys, Music Behavior sessions/Apple
               Events, app launching, haptics, permissions
  UI/          Menu bar item, settings window, HUD
Sources/HotEdge/     entry point, --dump-touches, --diagnose, --demo-hud
Tests/HotEdgeCoreTests/
docs/
  user/              end-user guides ([docs site](https://www.adarashagaihre.com.np/HotEdge/))
  developer/         contributor guides, including [pause flow](docs/developer/pause-flow.md)
  screenshots/       app screenshots used in the docs
  assets/            site icon and stylesheet
  llms.txt           LLM/agent summary and documentation index
  robots.txt         crawler rules and sitemap URL
hooks/
  llms.py            builds per-page Markdown copies and llms-full.txt
overrides/
  main.html          SEO meta tags, Open Graph, Twitter cards and JSON-LD
  partials/          accessible logo, search and page action overrides
```

For architecture, testing and release details, start with the
[developer guide](docs/developer/setup.md).

Two rules keep this maintainable:

1. **Hardware behind a protocol.** Anything that talks to the system (`LevelController`,
   `StatusItemDataSource`, `SystemActionPerforming`, `ApplicationLaunching`,
   `PermissionState`, `MediaKeySending`, `MusicSessionControlling`, `YouTubePlaybackDetecting`,
   `KeyboardActivity`, `systemHUDAvailability`) is injectable, so tests never touch real
   hardware or trigger Accessibility/Automation prompts.
2. **Gestures are data.** `SlideEngine` takes `TouchFrame`s and emits events; no
   AppKit, no I/O. If you add a gesture, add frames to
   `Tests/HotEdgeCoreTests/SlideEngineTests.swift` instead of testing by hand.

## Testing the UI

`make test` runs the full suite. For visual changes run:

```bash
make snapshots
open Snapshots
```

That renders, at 2×, every HUD state (levels, muted, brightness, top-edge seek
forward/backward, media glyphs and the "Nothing playing" message, light and
dark) plus every settings pane and the Music Behavior subscreen (default,
selected-sources and any-browser layouts) in both system appearances. Review the images, then
commit only what changed.

There are layout assertions too — HUD panel 300 × 64 with the bar at (70, 30, 208 × 4);
settings window 740 pt wide (232 pt sidebar + 508 pt detail pane), filling the available
screen height like System Settings with long content scrolling, every control on the same
trailing edge. HUD checks are exact; settings checks inject a reference screen frame and
allow a small tolerance for OS/font metric differences. If you change a metric on purpose,
update `HUDMetrics`/`Layout` and the expectations together.

## Testing the XHotEdge developer build

To test local changes on your Mac without replacing your installed HotEdge app:

```bash
make dev                        # or: ./scripts/dev-app.sh
./scripts/dev-app.sh --debug    # faster debug build
```

The script builds `XHotEdge.app` in the repository root with its own bundle id
(`io.github.aakku106.xhotedge`), stops running XHotEdge, HotEdge, SwipePad and
SlideSense processes, copies the latest settings into XHotEdge (HotEdge first,
then SwipePad, then SlideSense), and launches XHotEdge with Settings in front.
Each run refreshes XHotEdge's settings from the source app; `XHotEdge.app` is
gitignored and never part of a release.

XHotEdge is for local development and testing only — not daily use. It may
contain breaking changes or serious bugs. It always keeps its menu bar icon
visible and never registers itself to open at login, even if copied settings
have those options set the other way. XHotEdge uses its own preferences domain,
and production HotEdge never imports or copies settings from XHotEdge. Because
it has a separate bundle id macOS asks for Accessibility for XHotEdge separately
(using a stable signing certificate or identity keeps that permission across dev
rebuilds; ad-hoc signing resets it every time).

## Debugging on real hardware

```bash
swift run HotEdge --diagnose      # framework, permission, volume/brightness state
swift run HotEdge --dump-touches  # raw contacts: id, x, y, touch state
swift run HotEdge --demo-hud      # cycles the HUD on screen
```

`--dump-touches` prints normalised coordinates with `y` pointing towards the
screen. If an edge gesture responds along the wrong axis on your Mac, include
your model and the raw contact output in the issue.

## Pull requests

- One focused change per PR, with a sentence on _why_ in the description.
- `make test` must pass; add a test for behaviour that is not already covered.
- Match the surrounding style: 4-space indent, `// MARK:` sections, doc comments
  on types, no force-unwraps on user-facing data, no third-party packages.
- Keep the app itself fully local: no network calls, analytics or telemetry. See
  the project rule above.
- UI changes should keep the native macOS look: system fonts and colours, no
  custom chrome, no tick marks under sliders.
- Update the docs in `docs/user/` or `docs/developer/` when behavior or UI changes, and
  run `make docs-build` if you touch documentation or screenshots. Clear any strict-build
  warnings before opening a PR.

Commit messages: a short imperative subject (`Fix …`, `Add …`), then the reason
in the body if it is not obvious.

## Reporting a bug

Use the bug report template and include the output of `swift run HotEdge
--diagnose`, your Mac model and macOS version. That covers most of what is needed
to reproduce a gesture or brightness problem.
