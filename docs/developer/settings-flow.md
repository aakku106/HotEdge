---
description: "How HotEdge's System Settings-style sidebar, search filtering, detail panes and Music Behavior subscreen work."
---
# Settings flow

HotEdge's Settings window is a System Settings-style sidebar plus detail pane. The
sidebar groups the panes under **Gestures** and **App**, filters them as you type in the
search field, and shows **No Results** when no pane matches. Selecting a pane replaces
the detail pane; selecting **Music Behavior** in General pushes that subscreen into the
same window.

The flow, originally described in [CodeRabbit](https://coderabbit.ai)'s review of
[PR #9](https://github.com/aakku106/HotEdge/pull/9):

1. **User → SettingsSidebarView** — enter search text.
2. **SettingsSidebarView → SettingsTab** — match the query to pane metadata.
3. **User → SettingsSidebarView** — select a pane.
4. **SettingsView → SettingsDetailView** — show the selected pane.
