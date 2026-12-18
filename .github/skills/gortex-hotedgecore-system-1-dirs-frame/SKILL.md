---
name: gortex-hotedgecore-system-1-dirs-frame
description: "Work in the HotEdgeCore/System +1 dirs · frame area — 72 symbols across 2 files (95% cohesion)"
---

# HotEdgeCore/System +1 dirs · frame

72 symbols | 2 files | 95% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/System/NowPlayingController.swift`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/System/NowPlayingController.swift` | shared, script, path, setElapsedTime, runScript, ... |
| `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift` | testPauseCancelsActiveScrubWithoutFinalSeek, hud, testPauseDropsPendingScrubLookup, StubNowPlaying, drained, ... |

## Entry Points

- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testPauseSerializesWithInFlightTouchFrame`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testPauseDropsQueuedSlideEffectsEvenAfterResume`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testPauseDropsQueuedMediaCommandEvenAfterResume`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testNewerSlideRejectsPendingScrubLookup`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testCompletedScrubShowsSeekWhenLookupReturnsLater`

## Connected Communities

- **HotEdgeCore/Model +2 dirs · SlideEngine** (3 cross-edges)
- **HotEdgeCoreTests +3 dirs** (2 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-19")
explore(operation:"context", task:"understand HotEdgeCore/System +1 dirs · frame", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/AppCoordinatorTests.swift::AppCoordinatorTests.testPauseSerializesWithInFlightTouchFrame"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
