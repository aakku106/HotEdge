---
name: gortex-hotedgecore-system-1-dirs-stubaudio
description: "Work in the HotEdgeCore/System +1 dirs · StubAudio area — 26 symbols across 2 files (82% cohesion)"
---

# HotEdgeCore/System +1 dirs · StubAudio

26 symbols | 2 files | 82% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/System/AudioController.swift`
- `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/System/AudioController.swift` | AudioControlling |
| `Tests/HotEdgeCoreTests/AppCoordinatorTests.swift` | store, toggleMuteCount, level, nowPlaying, setLevel, ... |

## How to Explore

```
analyze(operation:"communities", id:"community-22")
explore(operation:"context", task:"understand HotEdgeCore/System +1 dirs · StubAudio", format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
