---
name: gortex-hotedgecore-3-dirs
description: "Work in the HotEdgeCore +3 dirs area — 68 symbols across 4 files (93% cohesion)"
---

# HotEdgeCore +3 dirs

68 symbols | 4 files | 93% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/AppCoordinator.swift`
- `Sources/HotEdgeCore/Model/SlideEngine.swift`
- `Sources/HotEdgeCore/Multitouch/TouchInput.swift`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/AppCoordinator.swift` | currentSnapshot, AppCoordinator.<init> |
| `Sources/HotEdgeCore/Model/SlideEngine.swift` | preciseSliding, bottomQuarterOnly, currentBrightness, tapToPlayEnabled, quickMuteEnabled, ... |
| `Sources/HotEdgeCore/Multitouch/TouchInput.swift` | timestamp, TouchContact.<init>, TouchFrame, TouchContact, y, ... |
| `Tests/HotEdgeCoreTests/SlideEngineTests.swift` | testRequiredModifierBlocksSlide, testSecondFingerModeIgnoresBothFingersOnEdges, testDoubleTapCornerMutes, testMiddleTouchIsIgnored, makeEngine, ... |

## Entry Points

- `Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testPausedConfigurationIgnoresGestures`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testPausingMidScrubCancelsInsteadOfEnding`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testPausingMidSlideCancelsGestureAndDropsFurtherFrames`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testDroppedContactKeepsSlideAlive`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testTopEdgeScrubEmitsBeginUpdateAndEnd`

## Connected Communities

- **HotEdgeCore/Model +2 dirs · SlideEngine** (4 cross-edges)
- **HotEdgeCore · start** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-29")
explore(operation:"context", task:"understand HotEdgeCore +3 dirs", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/SlideEngineTests.swift::SlideEngineTests.testPausedConfigurationIgnoresGestures"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
