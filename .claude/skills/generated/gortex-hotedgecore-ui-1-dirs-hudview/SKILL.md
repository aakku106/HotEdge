---
name: gortex-hotedgecore-ui-1-dirs-hudview
description: "Work in the HotEdgeCore/UI +1 dirs · HUDView area — 94 symbols across 2 files (89% cohesion)"
---

# HotEdgeCore/UI +1 dirs · HUDView

94 symbols | 2 files | 89% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/UI/HUDView.swift`
- `Tests/HotEdgeCoreTests/HUDLayoutTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/UI/HUDView.swift` | iconBoxWidth, fill, current, viewDidChangeBackingProperties, timeGap, ... |
| `Tests/HotEdgeCoreTests/HUDLayoutTests.swift` | renderPNG, testSnapshotRendersEveryState, testPanelSizeConstant |

## Entry Points

- `Tests/HotEdgeCoreTests/HUDLayoutTests.swift::HUDLayoutTests.testSnapshotRendersEveryState`

## Connected Communities

- **HotEdgeCoreTests · laidOut** (1 cross-edges)
- **HotEdgeCore · withoutAnimations** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-14")
explore(operation:"context", task:"understand HotEdgeCore/UI +1 dirs · HUDView", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/HUDLayoutTests.swift::HUDLayoutTests.testSnapshotRendersEveryState"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
