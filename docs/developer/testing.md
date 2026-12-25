---
description: "Run HotEdge unit tests, visual snapshots and the XHotEdge developer build, plus testing conventions for hardware-facing code."
---
# Testing

The SwiftPM test suite covers the gesture engine, settings, HUD layout, settings window
layout, menu bar behavior, Music Behavior and coordinator wiring.

## Run the tests

```sh
make test
```

Focused runs:

```sh
swift test --filter SlideEngineTests
swift test --filter SlideEngineTests/testRightHotEdgeChangesVolume
```

The default run skips the opt-in snapshot tests because `HOTEDGE_SNAPSHOT_DIR` is unset;
`make snapshots` runs those. Tests must not touch real hardware or trigger Accessibility or
Automation permission prompts. Keep hardware-facing code behind the injection protocols
described in [Architecture](architecture.md).

Add gesture behavior tests to `Tests/HotEdgeCoreTests/SlideEngineTests.swift` by feeding
`TouchFrame` sequences to the engine instead of testing gestures only by hand. Add a test
for any behavior change that is not already covered.

## Visual snapshots

For UI changes, render the snapshots and inspect them:

```sh
make snapshots
open Snapshots
```

`make snapshots` sets `HOTEDGE_SNAPSHOT_DIR` and runs `HUDLayoutTests` and
`SettingsWindowTests`, writing 2× PNGs into the gitignored `Snapshots/` folder. It renders:

- Every HUD state: volume, muted, brightness, top-edge seek forward and backward, media
  glyphs, the "Nothing playing" message, and light and dark appearances.
- Every settings pane and the Music Behavior subscreen in its default, selected-sources and
  any-browser layouts, in both system appearances.

Review the images before committing UI work. If a visual change is intentional, update the
docs screenshots in `docs/screenshots/` too, then run `make docs-build`.

## Layout assertions

Layout expectations are asserted in tests, so code and expectations must change together:

- HUD panel: 300 × 64 with 16 segments; bar at `(70, 30, 208 × 4)` — exact checks.
- Settings window: 740 pt wide (232 pt sidebar + 508 pt detail pane), matching System
  Settings, and fills the available screen height minus a 1 pt inset; every control shares
  the same trailing edge. Settings tests inject a reference screen frame and allow a small
  tolerance for OS/font metric differences; long General content, paused-app lists and
  short-screen Trackpad content scroll instead of resizing the window.
- Music Behavior and Trackpad panes must fit within the tall window, within that tolerance.

If you change a metric on purpose, update `HUDMetrics` / `Layout` and its test expectations
in the same change.

## XHotEdge developer build

To test local changes against your own settings without replacing the installed HotEdge:

```sh
make dev                         # or: ./scripts/dev-app.sh
./scripts/dev-app.sh --debug     # faster debug build
```

`XHotEdge.app` is built in the repository root with its own bundle id
(`io.github.aakku106.xhotedge`) and executable name. The script stops running XHotEdge,
HotEdge, SwipePad and SlideSense processes, copies the latest available settings into
XHotEdge (HotEdge first, then SwipePad, then SlideSense), and launches XHotEdge with
Settings in front. Each run refreshes XHotEdge's settings from the source app.

XHotEdge is for local development and testing only — **not daily use**. It may contain
breaking changes or serious bugs. Your installed `HotEdge.app` is left intact but is quit
while you test. XHotEdge:

- Always keeps its menu bar icon visible and never registers to open at login, even if
  copied settings say otherwise.
- Uses its own preferences domain; production HotEdge never imports or copies settings from
  XHotEdge.
- Has a separate bundle id, so macOS asks for Accessibility permission separately. Stable
  signing keeps that permission across dev rebuilds; ad-hoc signing resets it every time.
- `XHotEdge.app` is gitignored and never part of a release.

## Documentation checks

```sh
make docs-build
```

Builds the Material for MkDocs site in strict mode, failing on broken local links, missing
anchors, missing navigation targets and similar warnings. The build also writes a raw
Markdown copy of every page, generates `llms-full.txt` and copies `docs/llms.txt`; keep
`docs/llms.txt` in sync with the navigation. The docs workflow also builds on documentation
pull requests.

## Continuous integration

`.github/workflows/ci.yml` runs on pull requests (and manual dispatch), not ordinary pushes.
It builds a release binary, runs `make test`, assembles and ad-hoc signs the app, and
verifies the bundle signature. Release binaries are produced separately by the tag-driven
release workflow — see [Releasing](releasing.md).
