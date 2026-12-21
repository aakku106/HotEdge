---
name: gortex-hotedgecore-ui-1-dirs-settingswindowcontroller
description: "Work in the HotEdgeCore/UI +1 dirs · SettingsWindowController area — 98 symbols across 4 files (92% cohesion)"
---

# HotEdgeCore/UI +1 dirs · SettingsWindowController

98 symbols | 4 files | 92% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/UI/HUDController.swift`
- `Sources/HotEdgeCore/UI/SettingsView.swift`
- `Sources/HotEdgeCore/UI/SettingsWindowController.swift`
- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/UI/HUDController.swift` | fadeInDuration, visibleDuration, marginFromMenuBar, fadeOutDuration, Layout, ... |
| `Sources/HotEdgeCore/UI/SettingsView.swift` | feel, PermissionState.<init>, startup, SettingsView, body, ... |
| `Sources/HotEdgeCore/UI/SettingsWindowController.swift` | onQuit, hosting, show, selectedTab, hostingController, ... |
| `Tests/HotEdgeCoreTests/SettingsWindowTests.swift` | height, testSelectionBindingDrivesTabView, changed, persisted, stub, ... |

## Entry Points

- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift::SettingsWindowTests.testWritesSnapshotsWhenRequested`
- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift::SettingsWindowTests.testWritesGrantedPermissionSnapshot`
- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift::SettingsWindowTests.testWindowUsesDocumentedSizeAndChrome`
- `Tests/HotEdgeCoreTests/SettingsWindowTests.swift::SettingsWindowTests.testSettingsControlsWriteThroughToStore`

## Connected Communities

- **HotEdgeCoreTests +3 dirs** (2 cross-edges)

## How to Explore

```
analyze(operation:"communities", id:"community-27")
explore(operation:"context", task:"understand HotEdgeCore/UI +1 dirs · SettingsWindowController", format:"gcx")
relations(operation:"usages", target:{symbol:"Tests/HotEdgeCoreTests/SettingsWindowTests.swift::SettingsWindowTests.testWritesSnapshotsWhenRequested"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
