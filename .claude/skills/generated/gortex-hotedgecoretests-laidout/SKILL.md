---
name: gortex-hotedgecoretests-laidout
description: "Work in the HotEdgeCoreTests · laidOut area — 35 symbols across 1 files (94% cohesion)"
---

# HotEdgeCoreTests · laidOut

35 symbols | 1 files | 94% cohesion

## When to Use

Use this skill when working on files in:
- `Tests/HotEdgeCoreTests/HUDLayoutTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Tests/HotEdgeCoreTests/HUDLayoutTests.swift` | snapshotStates, testFillWidths, testLevelIconFrame, size, appearances, ... |

## Entry Points

- `Tests/HotEdgeCoreTests/HUDLayoutTests.swift::HUDLayoutTests.testScrubShowsTimeAndShortensBar`
- `Tests/HotEdgeCoreTests/HUDLayoutTests.swift::HUDLayoutTests.testMutedStateUsesSlashSymbolAndDimmedFill`

## Connected Communities

- **HotEdgeCore/UI +1 dirs · HUDView** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-25")
explore(operation:"context", task:"understand HotEdgeCoreTests · laidOut", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/HUDLayoutTests.swift::HUDLayoutTests.testScrubShowsTimeAndShortensBar"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
