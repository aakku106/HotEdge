---
description: "How HotEdge pauses gestures for chosen apps, timed pauses and menu bar pause, and resumes on app changes or wake."
---
# Pause flow

HotEdge pauses gestures while the frontmost app is in **Settings → General →
Paused Apps**, or while a menu-bar pause is active. The same refresh also runs when a
timed pause expires, when pause settings change, or after wake, so an
in-progress gesture cannot keep changing volume or brightness while paused.

The flow, originally described in [CodeRabbit](https://coderabbit.ai)'s review of
[PR #1](https://github.com/aakku106/HotEdge/pull/1):

1. **Workspace → AppCoordinator** — report frontmost-app activation.
2. **AppCoordinator → Settings** — check the paused-app list and timed-pause state.
3. **Settings → AppCoordinator** — return the pause state.
4. **AppCoordinator → SlideEngine** — update the paused configuration.
5. **SlideEngine** — reset gesture state and drop frames while paused.
6. **AppCoordinator → SystemCursor** — release the frozen cursor when pause becomes
   active.
