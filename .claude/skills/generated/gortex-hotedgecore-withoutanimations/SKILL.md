---
name: gortex-hotedgecore-withoutanimations
description: "Work in the HotEdgeCore · withoutAnimations area — 21 symbols across 3 files (81% cohesion)"
---

# HotEdgeCore · withoutAnimations

21 symbols | 3 files | 81% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Model/Settings.swift`
- `Sources/HotEdgeCore/UI/HUDView.swift`
- `Sources/HotEdgeCore/UI/SettingsView.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Model/Settings.swift` | light, AppearanceMode, system, label, id, ... |
| `Sources/HotEdgeCore/UI/HUDView.swift` | configure, levelSymbolName, applyColors, applyIcon, resolvedContentColor, ... |
| `Sources/HotEdgeCore/UI/SettingsView.swift` | body, hotEdgeGlassButton, HotEdgeGlassButtonModifier |

## How to Explore

```
analyze(operation:"communities", id:"community-15")
explore(operation:"context", task:"understand HotEdgeCore · withoutAnimations", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
