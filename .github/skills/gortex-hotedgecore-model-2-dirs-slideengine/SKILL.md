---
name: gortex-hotedgecore-model-2-dirs-slideengine
description: "Work in the HotEdgeCore/Model +2 dirs · SlideEngine area — 88 symbols across 4 files (78% cohesion)"
---

# HotEdgeCore/Model +2 dirs · SlideEngine

88 symbols | 4 files | 78% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Model/Settings.swift`
- `Sources/HotEdgeCore/Model/SlideEngine.swift`
- `Sources/HotEdgeCore/UI/SettingsView.swift`
- `Tests/HotEdgeCoreTests/SlideEngineTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Model/Settings.swift` | toggled, id, brightness, EdgeAction, symbolName, ... |
| `Sources/HotEdgeCore/Model/SlideEngine.swift` | gesture, SlideEngine, lastCornerTap, isTap, SlideEngineDelegate, ... |
| `Sources/HotEdgeCore/UI/SettingsView.swift` | actionPicker |
| `Tests/HotEdgeCoreTests/SlideEngineTests.swift` | slideEngine, ticks, slideEngine, cancelledSlides, slideEngine, ... |

## How to Explore

```
analyze(operation:"communities", id:"community-28")
explore(operation:"context", task:"understand HotEdgeCore/Model +2 dirs · SlideEngine", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
