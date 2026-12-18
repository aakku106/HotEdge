---
name: gortex-hotedgecore-begin
description: "Work in the HotEdgeCore · begin area — 52 symbols across 3 files (85% cohesion)"
---

# HotEdgeCore · begin

52 symbols | 3 files | 85% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Model/EdgeGeometry.swift`
- `Sources/HotEdgeCore/Model/SlideEngine.swift`
- `Sources/HotEdgeCore/Multitouch/TouchInput.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Model/EdgeGeometry.swift` | isQuickMuteCorner, right, left, edge, travelSpan, ... |
| `Sources/HotEdgeCore/Model/SlideEngine.swift` | slideEngineDidCancelScrub, Gesture, modifierRequirementSatisfied, reset, media, ... |
| `Sources/HotEdgeCore/Multitouch/TouchInput.swift` | state, shift, rawValue, fn, control, ... |

## Connected Communities

- **HotEdgeCore/Model +1 dirs** (3 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-5")
explore(operation:"context", task:"understand HotEdgeCore · begin", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
