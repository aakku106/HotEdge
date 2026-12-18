---
name: gortex-hotedgecore-multitouch
description: "Work in the HotEdgeCore/Multitouch area — 72 symbols across 1 files (98% cohesion)"
---

# HotEdgeCore/Multitouch

72 symbols | 1 files | 98% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Multitouch/TrackpadMonitor.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Multitouch/TrackpadMonitor.swift` | stateLock, unknown5a, identifier, onFrame, absolute, ... |

## Entry Points

- `Sources/HotEdgeCore/Multitouch/TrackpadMonitor.swift::MultitouchLibrary.<init>_L95`
- `Sources/HotEdgeCore/Multitouch/TrackpadMonitor.swift::TrackpadDiagnostics.dump`

## How to Explore

```
analyze(operation:"communities", id:"community-6")
explore(operation:"context", task:"understand HotEdgeCore/Multitouch", format:"gcx")
relations(operation:"usages", target:{symbol:"Sources/HotEdgeCore/Multitouch/TrackpadMonitor.swift::MultitouchLibrary.<init>_L95"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
