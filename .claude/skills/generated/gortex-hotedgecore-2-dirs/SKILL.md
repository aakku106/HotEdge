---
name: gortex-hotedgecore-2-dirs
description: "Work in the HotEdgeCore +2 dirs area — 80 symbols across 3 files (82% cohesion)"
---

# HotEdgeCore +2 dirs

80 symbols | 3 files | 82% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/AppCoordinator.swift`
- `Sources/HotEdgeCore/UI/StatusItemController.swift`
- `Tests/HotEdgeCoreTests/StatusItemTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/AppCoordinator.swift` | slideEngine, slideEngine, pauseTimer, settings, actionGeneration, ... |
| `Sources/HotEdgeCore/UI/StatusItemController.swift` | StatusItemDataSource |
| `Tests/HotEdgeCoreTests/StatusItemTests.swift` | StubSource, requestSettings, requestQuit, volumeLevel, quitRequests, ... |

## Entry Points

- `Sources/HotEdgeCore/AppCoordinator.swift::AppCoordinator.slideEngine_L553`

## Connected Communities

- **HotEdgeCore · start** (2 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-2")
explore(operation:"context", task:"understand HotEdgeCore +2 dirs", format:"gcx")
relations(operation:"usages", target:{symbol:"Sources/HotEdgeCore/AppCoordinator.swift::AppCoordinator.slideEngine_L553"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
