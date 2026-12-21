# Pause flow

HotEdge pauses gestures while the frontmost app is in **Settings → General →
Paused Apps**, or while a menu-bar pause is active. The same refresh also runs when a
timed pause expires, when pause settings change, or after wake, so an
in-progress gesture cannot keep changing volume or brightness while paused.

This sequence diagram is copied from [CodeRabbit](https://coderabbit.ai)'s review
of [PR #1](https://github.com/aakku106/HotEdge/pull/1):

```mermaid
sequenceDiagram
  Workspace->>AppCoordinator: Report frontmost-app activation
  AppCoordinator->>Settings: Check app and timed-pause state
  Settings-->>AppCoordinator: Return pause state
  AppCoordinator->>SlideEngine: Update paused configuration
  SlideEngine->>SlideEngine: Reset gesture state and drop frames
  AppCoordinator->>SystemCursor: Release frozen cursor when pause becomes active
```
