---
name: gortex-hotedgecore-ui-1-dirs-stubhud
description: "Work in the HotEdgeCore/UI +1 dirs · StubHUD area — 24 symbols across 2 files (87% cohesion)"
---

# HotEdgeCore/UI +1 dirs · StubHUD

24 symbols | 2 files | 87% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/UI/HUDController.swift`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/UI/HUDController.swift` | previous, MediaSymbol, next, HUDControlling, playPause |
| `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift` | levels, duration, scrubs, showMessage, HUDFill, ... |

## How to Explore

```
analyze(operation:"communities", id:"community-21")
explore(operation:"context", task:"understand HotEdgeCore/UI +1 dirs · StubHUD", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
