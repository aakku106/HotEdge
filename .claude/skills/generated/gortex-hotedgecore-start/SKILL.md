---
name: gortex-hotedgecore-start
description: "Work in the HotEdgeCore · start area — 23 symbols across 2 files (77% cohesion)"
---

# HotEdgeCore · start

23 symbols | 2 files | 77% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/AppCoordinator.swift`
- `Sources/HotEdgeCore/AppDelegate.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/AppCoordinator.swift` | startMonitoring, refreshLevelsNow, requestSettings, levelsDidChange, expireTimedPauseIfNeeded, ... |
| `Sources/HotEdgeCore/AppDelegate.swift` | applicationShouldHandleReopen, coordinator, AppDelegate, applicationDidFinishLaunching, applicationWillTerminate, ... |

## Connected Communities

- **HotEdgeCore +2 dirs** (3 cross-edges)
- **HotEdgeCore/UI +1 dirs · SettingsWindowController** (1 cross-edges)
- **HotEdgeCore/UI · StatusItemController** (1 cross-edges)
- **HotEdgeCore +3 dirs** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-1")
explore(operation:"context", task:"understand HotEdgeCore · start", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
