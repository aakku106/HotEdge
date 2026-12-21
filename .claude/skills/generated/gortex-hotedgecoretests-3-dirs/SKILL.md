---
name: gortex-hotedgecoretests-3-dirs
description: "Work in the HotEdgeCoreTests +3 dirs area — 116 symbols across 6 files (92% cohesion)"
---

# HotEdgeCoreTests +3 dirs

116 symbols | 6 files | 92% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Model/Settings.swift`
- `Sources/HotEdgeCore/UI/SettingsView.swift`
- `Sources/QuitCheck/main.swift`
- `Tests/HotEdgeCoreTests/SettingsTests.swift`
- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift`
- `Tests/HotEdgeCoreTests/StatusItemTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Model/Settings.swift` | PausedApp.<init>, key, PausedApp.<init>, pausedApps, LossyDecodable.<init>, ... |
| `Sources/HotEdgeCore/UI/SettingsView.swift` | chooseAppsToPause |
| `Sources/QuitCheck/main.swift` | applicationDidFinishLaunching |
| `Tests/HotEdgeCoreTests/SettingsTests.swift` | suiteName, reloaded, start, testSwappedReadsAndWritesBothEdges, legacySuite, ... |
| `Tests/HotEdgeCoreTests/SettingsWindowTests.swift` | testWritesPausedAppsSnapshot, writeSnapshot |
| `Tests/HotEdgeCoreTests/StatusItemTests.swift` | setUp |

## Entry Points

- `Tests/HotEdgeCoreTests/SettingsTests.swift::SettingsTests.testPauseStateTimedAndIndefinite`
- `Sources/QuitCheck/main.swift::AppDelegate.applicationDidFinishLaunching`
- `Tests/HotEdgeCoreTests/SettingsTests.swift::SettingsTests.testMigratesLegacySwipePadSettingsOnce`
- `Tests/HotEdgeCoreTests/SettingsTests.swift::SettingsTests.testPausedAppsRoundTripAndHelpers`
- `Tests/HotEdgeCoreTests/SettingsTests.swift::SettingsTests.testMigratesLegacySlideSenseSettings`

## Connected Communities

- **HotEdgeCore/UI +1 dirs · SettingsWindowController** (3 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-4")
explore(operation:"context", task:"understand HotEdgeCoreTests +3 dirs", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/SettingsTests.swift::SettingsTests.testPauseStateTimedAndIndefinite"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
