---
name: gortex-hotedgecoretests-items
description: "Work in the HotEdgeCoreTests · items area — 34 symbols across 1 files (97% cohesion)"
---

# HotEdgeCoreTests · items

34 symbols | 1 files | 97% cohesion

## When to Use

Use this skill when working on files in:
- `Tests/HotEdgeCoreTests/StatusItemTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Tests/HotEdgeCoreTests/StatusItemTests.swift` | testMutedReadout, testRefreshKeepsTheSameMenuObject, volume, items, testExpiredTimedPauseShowsAsResumed, ... |

## Entry Points

- `Tests/HotEdgeCoreTests/StatusItemTests.swift::StatusItemTests.testPauseActionsUpdateStoreAndMenu`
- `Tests/HotEdgeCoreTests/StatusItemTests.swift::StatusItemTests.testMenuIsMinimalAndOrdered`
- `Tests/HotEdgeCoreTests/StatusItemTests.swift::StatusItemTests.testPauseMenuStatesFollowSettings`
- `Tests/HotEdgeCoreTests/StatusItemTests.swift::StatusItemTests.testReadoutItemsAreDisabledAndPlain`

## Connected Communities

- **HotEdgeCore/UI · StatusItemController** (1 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-30")
explore(operation:"context", task:"understand HotEdgeCoreTests · items", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/StatusItemTests.swift::StatusItemTests.testPauseActionsUpdateStoreAndMenu"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
