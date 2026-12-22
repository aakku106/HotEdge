# Troubleshooting

## macOS will not open HotEdge

Releases are ad-hoc signed and not notarized, so Gatekeeper asks for approval on first
launch. Open **System Settings → Privacy & Security**, click **Open Anyway** next to
HotEdge, then open HotEdge again and click **Open**. If you installed with Homebrew, check
that the installation finished with `brew install --cask hotedge`.

If you built the app yourself, stable code signing avoids repeated prompts: see
[Development setup](../developer/setup.md#code-signing).

## HotEdge asks for Accessibility again after rebuilding

Ad-hoc signed builds change their signature on every rebuild, so macOS treats each build as
a new app. Use a local `"HotEdge Local Signing"` certificate or an Apple Development /
Developer ID identity so the signature stays stable. If you are using XHotEdge, grant
Accessibility to XHotEdge separately from HotEdge.

## Gestures do not work

Check these in order:

1. **Use two fingers.** Edge slides and swipes need one resting finger away from the edges
   and a second finger along the edge. One-finger touches are ignored unless they are a
   corner or edge-middle double-tap.
2. **Check the edge is enabled.** Open **Settings → Trackpad** and make sure the edge is switched
   on and has the action you expect.
3. **Check the gesture area.** If **Bottom Quarter Only** is on, side-edge gestures only
   respond in the lower quarter. Adjust **Edge Width** if you are not reaching the edge
   region, or **Sensitivity** if a slide feels too short or too long.
4. **Check pause states.** Open the menu bar menu, select **Enabled** if it is off, and
   select **Resume** if a pause is active. Check **Settings → General → Paused Apps** for the
   app in front.
5. **Check the middle app.** An enabled middle app owns double-taps in that edge's middle
   region, taking priority over Media double-tap play/pause. Turn that edge's middle app
   switch off to get play/pause back.
6. **Check tap protection.** After typing, taps are ignored for the configured cooldown by
   default 1 second. Contacts held through typing stay ineligible until they lift. Adjust or
   turn off **Typing Tap Protection** in **Settings → Behavior**.

## Volume, brightness or media shortcuts do not work

- **Native HUD does not appear:** Accessibility enables the native macOS HUD and media keys.
  Grant it in **Settings → General → Permissions → Accessibility**. Without it, HotEdge uses
  its own HUD and direct volume/brightness control automatically.
- **Media edges or play/pause do nothing:** grant Accessibility. Media keys are sent as
  system key events. Also check that the edge is assigned to **Media** and enabled.
- **Brightness works for some displays only:** HotEdge controls built-in display brightness
  through DisplayServices, falling back to brightness key events when precise control is
  unavailable.
- **Next / previous does nothing:** these send the keyboard's ⏮ / ⏭ keys, so the player must
  respond to those keys. Some players do not.
- **Seek stops working after a macOS update:** seeking uses Apple's private Now Playing
  system, which a future macOS update could change. Check that something is playing and that
  the player exposes Now Playing information.

## Music Behavior is not pausing or resuming

- **Enable it first.** Music Behavior is off by default in **Settings → General → Music
  Behavior**. Grant **Automation** when macOS asks; check **System Settings → Privacy &
  Security → Automation** if you previously denied it.
- **Pick a trigger.** Browser triggers need either **Pause for Any Browser Audio** or
  **Pause for YouTube Playback** on. They cannot both be on: enabling one turns the other
  off. Selected applications only trigger when the toggle is on and the list is not empty.
- **Check browser support.** Firefox is not supported and is ignored. Supported browsers are
  Safari, Chrome, Arc, Brave, Edge, Vivaldi, Opera and Chromium.
- **Check the music source.** In **Selected Music Apps** mode, only apps in the list can be
  paused; adding none means nothing is paused. **Any Detected Media App** skips the browser
  or app that triggered the pause.
- **Allow a short grace period.** After browser audio stops, HotEdge waits about two seconds
  before resuming music it paused. If you resumed or started music manually, it leaves that
  alone.
- **Any Browser Audio is dormant:** that mode needs CoreAudio process output events. On
  systems where they are unavailable, use **Pause for YouTube Playback**, which keeps a
  polling fallback.

## Low Power Mode does not activate

The first attempt tries passwordless `sudo pmset`; if that is not configured, macOS shows an
administrator approval prompt. Approve it to enable Low Power Mode, or cancel to leave it
unchanged.

## Menu bar icon disappeared

**Show Menu Bar Icon** was turned off in **Settings → General → Startup & Menu Bar**. Reopen
HotEdge from Finder, Launchpad or Spotlight; the app is still running and Settings opens
again. Turn the switch back on if you want the icon visible.

## HotEdge does not open at login

**Open at Login** requires running from an app bundle, such as `HotEdge.app` in
`/Applications`. Check the toggle in **Settings → General → Startup & Menu Bar** and macOS
login items in **System Settings → General → Login Items**. The XHotEdge developer build
never registers at login by design.

## Reset settings or uninstall

- **Reset settings:** **Settings → General → Application → Restore Defaults…**.
- **Uninstall:** turn off **Open at Login**, quit HotEdge, delete `/Applications/HotEdge.app`,
  and optionally remove HotEdge's preferences with `defaults delete io.github.aakku106.hotedge`.

For a manual reset, quit HotEdge, then clear its stored settings key and write an empty JSON
object so legacy SwipePad or SlideSense preferences are not imported again:

```sh
defaults delete io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1
defaults write io.github.aakku106.hotedge io.github.aakku106.hotedge.settings.v1 -data 7b7d
```

These commands touch only HotEdge's preferences and leave SwipePad and SlideSense data
intact.

## Reporting a bug

Open an issue on the [HotEdge repository](https://github.com/aakku106/HotEdge/issues) and
include:

- HotEdge version (shown in **Settings → General → About HotEdge**) and macOS version.
- Your Mac model and whether it has a built-in Force Touch trackpad.
- Steps to reproduce and what you expected instead.
- For gesture or edge-geometry problems, include the raw contact output from
  `swift run HotEdge --dump-touches` if you have a source checkout, and the output of
  `swift run HotEdge --diagnose`.
