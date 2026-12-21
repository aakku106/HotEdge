---
name: gortex-hotedgecore-settingstabcontent
description: "Work in the HotEdgeCore · SettingsTabContent area — 45 symbols across 3 files (84% cohesion)"
---

# HotEdgeCore · SettingsTabContent

45 symbols | 3 files | 84% cohesion

## When to Use

Use this skill when working on files in:
- `Sources/HotEdgeCore/Model/Settings.swift`
- `Sources/HotEdgeCore/System/AccessibilityPermission.swift`
- `Sources/HotEdgeCore/UI/SettingsView.swift`

## Key Files

| File | Symbols |
|------|---------|
| `Sources/HotEdgeCore/Model/Settings.swift` | option, none, ModifierRequirement, fn, id, ... |
| `Sources/HotEdgeCore/System/AccessibilityPermission.swift` | url, isTrusted, requestIfNeeded, openSystemSettings, AccessibilityPermission, ... |
| `Sources/HotEdgeCore/UI/SettingsView.swift` | extrasForm, store, appPickerState, tab, edgesForm, ... |

## Entry Points

- `Sources/HotEdgeCore/UI/SettingsView.swift::SettingsTabContent.slider`

## How to Explore

```
analyze(operation:"communities", id:"community-0")
explore(operation:"context", task:"understand HotEdgeCore · SettingsTabContent", format:"gcx")
relations(operation:"usages", target:{symbol:"Sources/HotEdgeCore/UI/SettingsView.swift::SettingsTabContent.slider"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
