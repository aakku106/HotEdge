---
name: gortex-hotedgecore-system-1-dirs-brightnesscontroller
description: "Work in the HotEdgeCore/System +1 dirs · BrightnessController area — 31 symbols across 3 files (91% cohesion)"
---

# HotEdgeCore/System +1 dirs · BrightnessController

31 symbols | 3 files | 91% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/System/BrightnessController.swift`
- `Sources/HotEdgeCore/System/LevelController.swift`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/System/BrightnessController.swift` | cachedLevel, supportsPreciseControl, builtInDisplay, refresh, value, ... |
| `Sources/HotEdgeCore/System/LevelController.swift` | LevelController |
| `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift` | refreshCount, clamped, isMuted, StubLevel.<init>, level, ... |

## How to Explore

```
analyze(operation:"communities", id:"community-8")
explore(operation:"context", task:"understand HotEdgeCore/System +1 dirs · BrightnessController", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
