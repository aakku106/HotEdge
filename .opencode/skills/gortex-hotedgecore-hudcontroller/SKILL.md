---
name: gortex-hotedgecore-hudcontroller
description: "Work in the HotEdgeCore · HUDController area — 36 symbols across 2 files (91% cohesion)"
---

# HotEdgeCore · HUDController

36 symbols | 2 files | 91% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/AppCoordinator.swift`
- `Sources/HotEdgeCore/UI/HUDController.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/AppCoordinator.swift` | AppCoordinator.<init> |
| `Sources/HotEdgeCore/UI/HUDController.swift` | hudView, mouse, showScrub, presentScrub, HUDPanel, ... |

## Connected Communities

- **HotEdgeCore · withoutAnimations** (1 cross-edges)
- **HotEdgeCore/UI +1 dirs · HUDView** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-13")
explore(operation:"context", task:"understand HotEdgeCore · HUDController", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
