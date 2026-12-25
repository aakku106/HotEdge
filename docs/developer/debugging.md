---
description: "Debug HotEdge on real MacBook hardware with --dump-touches, --diagnose, --demo-hud and diagnostics."
---
# Debugging on real hardware

Some behavior — especially edge geometry, wake/reconnect and system HUD fallbacks — can only
be verified on a real MacBook trackpad. These command-line flags help inspect it.

## Diagnostics

```sh
swift run HotEdge --diagnose
```

Prints the version, macOS version, whether `MultitouchSupport` is available, whether
precise brightness control is available, Accessibility and post-event access, login-item
support (running outside an app bundle reports unsupported), current volume/mute and
brightness levels, and built-in display IDs. Include this output in bug reports.

## Raw touch contacts

```sh
swift run HotEdge --dump-touches
```

Prints 30 seconds of raw contacts: contact ID, normalized `x` and `y`, and touch state.
Coordinates are 0…1 with **y growing toward the screen**. If an edge gesture responds along
the wrong axis on a particular Mac, include your model and the raw contact output in the
issue.

## HUD tour

```sh
swift run HotEdge --demo-hud
```

Cycles the custom HUD states on screen. Useful for checking HUD appearance and layout
without triggering gestures.

## Development build for hands-on testing

Use `make dev` or `./scripts/dev-app.sh` to build `XHotEdge.app` beside the installed app,
copy settings, and open its Settings window. See the
[XHotEdge developer build](testing.md#xhotedge-developer-build) for details, bundle IDs,
signing and settings isolation.

## Useful checks

- **Framework missing:** `--diagnose` reports `MultitouchSupport framework : MISSING`. The
  app requires the built-in framework and a Force Touch trackpad.
- **Permission state:** `Accessibility permission` covers the native HUD and media keys;
  `Post-event access` covers posting events. Without them, volume/brightness/mute use direct
  writes and HotEdge's HUD.
- **Pause problems:** use the menu bar pause/settings and inspect the pause behavior in
  [Pause flow](pause-flow.md); the coordinator resets in-progress gestures and releases the
  frozen cursor when pause starts.
- **Music Behavior:** check **Settings → General → Permissions** for Accessibility and
  **System Settings → Privacy & Security → Automation** for browser/music control. See also
  the user guide's
  [Music Behavior troubleshooting](../user/troubleshooting.md#music-behavior-is-not-pausing-or-resuming).
