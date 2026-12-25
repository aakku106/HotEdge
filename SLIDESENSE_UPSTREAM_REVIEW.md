# SlideSense Upstream Review

Review of the old maintainer repository [`shashvat1965/slidesense`](https://github.com/shashvat1965/slidesense) against the current HotEdge codebase.

- **HotEdge baseline:** branch `0.0.3` at `6c3b8ef` (version `0.0.2`), inspected on macOS 27.3.
- **Scope:** all 25 numbered upstream items. The upstream repository has 17 pull requests (none merged; #1 and #2 closed unmerged, the rest open) and 8 standalone issues (all open).
- **Also checked:** `m-alixn/SwipePad` (the previous fork in HotEdge's lineage). It has no issues or pull requests open/closed to review; upstream issue #23 is the SwipePad announcement.
- **Method:** read every upstream issue/PR body, relevant patches, file lists and comments, then verified each claim against current HotEdge source, tests and documentation. No application code was changed for this review.

## Status legend

| Status | Meaning |
| --- | --- |
| **Needs doing** | A real bug or useful change that still applies to current HotEdge. |
| **Partly needs doing** | Some of the upstream item is already done or does not fit HotEdge; specific parts still need work. |
| **Optional / good idea** | Valid enhancement or polish, but not a current bug. |
| **Already done / superseded** | HotEdge already implements it, or its architecture makes the upstream change unnecessary. |
| **Bad / risky / do not port** | The upstream approach is inferior, conflicts with HotEdge's design, or is unverified/unsafe as written. |
| **Good to ignore** | No action needed. |

## Summary table

| # | Kind | Upstream title | Status in HotEdge | Action |
| --- | --- | --- | --- | --- |
| 1 | PR (closed) | Show live levels in the menu bar icon | Not implemented | **Optional / good idea** |
| 2 | PR (closed) | Fix edge gestures that outlive the finger or start from pointer moves | Mostly superseded by two-finger model; stale/band edge cases remain | **Partly needs doing**; do not port the rewrite |
| 3 | Issue | Distribute/allow download through brew/homebrew | Homebrew tap + cask + release automation exist | **Already done**; ignore |
| 4 | PR | Extend Quick Mute across the top edge (+ AirPlay mute workaround) | Top-edge design conflicts; AirPlay mute workaround still applies | **Partly needs doing**: AirPlay only |
| 5 | PR | Fix edge tracking and Play/Pause controls | Play/Pause already done; edge tracking not done | **Partly needs doing**: gesture pieces |
| 6 | Issue | Slide using 2 fingers | All edge slides already require two fingers | **Already done**; ignore |
| 7 | PR | Require 2 fingers for edge slides | Weaker duplicate of HotEdge's model; unverified | **Already done / bad code**; ignore |
| 8 | PR | Constrain an active edge slide to the configured band | No band constraint during active slide | **Needs doing**; prefer #22's end-slide semantics |
| 9 | PR | Fix edge actions staying active after modifier release or finger lift | Modifier checks obsolete; lift/edge/gap/empty-frame fixes still needed | **Partly needs doing**; see #25/#22 |
| 10 | PR | Add an option to show the macOS volume and brightness HUD | Native HUD already default with fallback | **Already done / superseded**; ignore |
| 11 | Issue | Intel Mac support (x86_64) | Docs now state arm64-only prebuilt; universal build optional | **Optional / good idea** (docs already done) |
| 12 | PR | Prevent palm mistouches on the edge sliders | Bottom Quarter Only span fix is good; rest is risky/unverified | **Partly needs doing / risky parts** |
| 13 | PR | Build release apps as universal binaries | Same as #11; release is arm64-only | **Optional / good idea** |
| 14 | PR | Fix settings window clipping and crowding its tab strip | Different architecture already measures and fits every tab | **Already done / superseded**; ignore |
| 15 | PR | Add a setting to hide the menu bar icon | Implemented with reopen-to-Settings path | **Already done**; ignore |
| 16 | PR | Fix pointer disappearing while Settings is frontmost | Lifecycle mostly centralized; hide/show calls remain | **Partly needs doing**: drop cursor hide/show |
| 17 | PR | Stop accessibility button from re-running startup work | Updater removed; button no longer reruns startup | **Already done / obsolete**; ignore |
| 18 | Issue | Make edge swipe cooldown optional and prevent center swipes | Center swipes impossible; tap protection configurable to Off | **Already done**; ignore |
| 19 | Issue | Build fails with Command Line Tools on macOS 27: `@State` macro plugin | No `@State`; uses `@StateObject` property wrappers | **Already done**; ignore |
| 20 | PR | Build without the SwiftUI macro plugin | Not needed with HotEdge's `@StateObject` approach | **Already done / obsolete**; ignore |
| 21 | Issue | Two-finger modifier (hold one + slide another) | Universal two-finger model already mandatory | **Already done**; ignore |
| 22 | PR | Fix slide staying active after the finger leaves the edge | No band-exit check during active slide | **Needs doing** |
| 23 | Issue | Thank you note / SwipePad announcement | All listed SwipePad fixes already in HotEdge | **Already done / informational**; ignore |
| 24 | Issue | Use native macOS HUD for brightness and volume | Native HUD default with custom-HUD fallback | **Already done**; ignore |
| 25 | PR | Start a new slide from the current level after a lift | Stale-slide bug still present; level refresh can be skipped | **Needs doing** (high priority) |

## Prioritized findings

### Needs doing

1. **#25, #9, #5, #2 — edge gesture lifecycle after lift / gaps / empty frames.**
   A moved slide survives 1–5 missing frames and can be resumed by the next touch, especially when the driver reuses a contact slot or the pad sends one or two “off” frames then silence. This also leaves `AppCoordinator` thinking a slide is still active, so the next slide can start from a stale level. This is the highest-priority real bug.
2. **#22, #8, #9, #5 — leaving the edge band during an active slide.**
   `SlideEngine.update` only checks the edge when a gesture begins. Once started, moving toward the centre keeps changing the level and keeps the cursor frozen. End the slide with a small grace margin and release the pointer (preferred, #22), or at minimum hold/re-anchor (#8); do not leave the band unconstrained.
3. **#16 — remove `CGDisplayHideCursor` / `CGDisplayShowCursor`.**
   HotEdge now centralizes freeze cleanup, so the old unbalanced-count path is largely fixed, but the hide/show calls serve no purpose for a background menu-bar app and can still hide the pointer if Settings is active.
4. **#4 — AirPlay mute fallback.**
   CoreAudio mute writes do not stop audio on AirPlay outputs. Port the volume-to-zero/restore workaround and AirPlay detection; also verify the native-HUD mute-key path (`AppCoordinator.toggleMute()`).
5. **#12 — Bottom Quarter Only start-zone behavior.**
   HotEdge currently restricts where a side slide starts *and* compresses `travelSpan` to `0.75 × 0.25`, making the lower quarter extremely sensitive. Keeping the start restriction but using the full-height travel span is a concrete UX improvement.

### Optional / good ideas

- **#1 — live level bars in the menu bar icon.** Nice glanceable polish; HotEdge can draw the left/right bars (or bars for edges assigned volume/brightness), with muted/zero dots and tested pure state mapping. Not a bug.
- **#11 / #13 — universal Intel + Apple Silicon release.** Docs already clearly say prebuilt releases are Apple silicon-only and Intel builds from source. If Intel prebuilt support is wanted later: release-only `--arch arm64 --arch x86_64`, `lipo -verify_arch` in `release.yml`, update the Homebrew cask's `depends_on arch: :arm64`, and test under Rosetta/real Intel.
- **#12 — contact-size diagnostics / palm rejection research.** Expose the driver's `size`/axis in `--dump-touches` first, gather real hardware data, then consider an opt-in tested guard. Do not ship the unverified `1.6` cutoff as-is.
- **#2 — recorded touch fixtures as a test aid.** HotEdge already has `--dump-touches`; a recorded JSONL fixture path could help regression-test real hardware behavior, but it is not required to fix the outstanding bugs.

### Bad / risky / do not port as-is

- **#7:** requires “2+ fingers” with a same-column scroll heuristic. HotEdge's two-finger model (one resting finger away from edges + one edge finger, hold stillness enforced) is stronger and already tested; #7 had no tests, snapshots or hardware verification.
- **#12:** unverified palm-size cutoff (`maxFingerSize = 1.6`, the author calls it a guess), “Ignore While Typing” extending to edge slides (conflicts with HotEdge's documented behavior that two-finger edge slides still work during typing cooldown), flipping defaults for new installs, and author-reported lack of Xcode tests, snapshots and hardware validation. Take only the start-zone idea.
- **#4's top-edge Quick Mute:** conflicts with HotEdge's independent corner actions (top-right corner defaults to mute; any corner is configurable) and with top-edge Seek/middle double-tap actions. Only the AirPlay mute fix is relevant.
- **#8's hold/re-anchor alone:** keeping the gesture active and the cursor frozen while the finger is in the middle is an awkward fit for HotEdge's “Freeze Cursor” behavior; ending the slide and releasing the pointer (#22) is cleaner.
- **#9's modifier rechecks:** HotEdge removed required modifiers; Shift + Option is only a fine-control modifier. Port only the lifecycle fixes (lift, gap, edge exit, empty frames).
- **#2's full engine rewrite:** HotEdge already replaced the single-finger model with the two-finger model, direction locks and serialized coordinator state. Port only the specific stale/band/gap fixes.
- **#20's manual `State(initialValue:)` workaround:** HotEdge uses `@StateObject` with plain `ObservableObject` state; no `@State` exists and `StateObject` is still a regular property wrapper in the macOS 27.3 SDK.
- **#10's opt-in native HUD toggle:** HotEdge already uses the native HUD by default when key posting is available, with automatic fallback to direct writes + custom HUD. No toggle needed.

### Good to ignore (already done or not applicable)

Issues/PRs: **#3, #6, #7, #10, #14, #15, #17, #18, #19, #20, #21, #23, #24**. Also ignore the top-edge part of **#4**, the playback-controller part of **#5**, most of **#2**, the modifier parts of **#9**, and the palm/typing/default-flip parts of **#12**.

---

## Item-by-item review

### #1 — PR (closed, unmerged): Show live levels in the menu bar icon

**Upstream:** Replaces fixed two-bar artwork with live bars for the edge actions (brightness left, volume right; swapped with Swap Sides), muted/zero dots, pixel snapping, VoiceOver values, and redraws only on change.

**HotEdge today:** Not implemented. `StatusItemController` draws static 22×18 template artwork (`enabledIcon` / `disabledIcon`) with four fixed bars, and the menu readouts come from `StatusItemDataSource`. `StatusItemController.refresh()` updates menu titles/state and visibility, not icon levels. `AudioController.onChange` already provides event-driven pushes, and brightness is refreshed on touch/menu, so no timer would be needed.

**Verdict:** **Optional / good idea.** Not a bug or upstream blocker. If adopted, adapt the bar mapping to HotEdge's four independently assignable edges (the upstream two-bar assumption no longer maps cleanly), respect `showMenuBarIcon` / XHotEdge forced-visible behavior, and extract a pure icon-state value for unit tests plus snapshots.

### #2 — PR (closed, unmerged): Fix edge gestures that outlive the finger or start from pointer moves

**Upstream:** Large single-finger-engine rewrite: follow one contact ID, end on lift, 2% movement threshold with axis qualification, edge band/click-drag checks, empty frames forwarded, coordinator serialization, frozen pointer anchored at touch-down, media strip requiring a quick flat flick, plus recorded-touch fixtures and a `--record-touches` tool.

**HotEdge today:** Mostly superseded by HotEdge's two-finger model:
- `SlideEngine.processEdgeGesture` requires exactly two active contacts, one on an enabled edge and one hold finger away from edges; one-finger pointer moves cannot start an edge action.
- Direction locks exist for level (`SlideEngine.swift` around lines 489–499), Media (527–536) and Seek (549–558).
- Hold-finger movement cancels the gesture (356–365); three or more fingers cancels.
- `AppCoordinator` serializes frame processing and reset/revoke paths with `stateLock`, and pause/disable/stop revoke gestures and release the cursor.
- `TrackpadMonitor` reconnects after wake and retries initial device discovery.

Still missing from the upstream bug class:
- `TrackpadMonitor.handle` drops zero-contact frames (`guard !contacts.isEmpty else { return }`, line 310).
- A moved slide survives 1–2 “off” frames then silence and can be inherited by the next touch (#25).
- No active-slide band-exit check (#22/#8).
- Contact-slot reuse after a gap is not guarded (#25/#9).
- No click-drag/button-state check (less urgent under the two-finger model, but still unverified).

**Verdict:** **Mostly already done / partly needs doing; do not port the rewrite.** Fix the remaining stale-gesture and band-exit bugs through #25, #9 and #22. A recorded-fixture regression harness would be a reasonable optional test aid.

### #3 — Issue: Distribute/allow download through brew/homebrew

**Upstream:** Requests a Homebrew formula/cask for easier install/update.

**HotEdge today:** Already shipped: README and `docs/user/getting-started.md` document `brew tap aakku106/tap` / `brew install --cask hotedge`; `.github/workflows/release.yml` updates `Casks/hotedge.rb` via `scripts/update-homebrew-cask.sh`; `docs/developer/releasing.md` documents the token/cask flow. The cask currently declares `depends_on arch: :arm64`, matching the release.

**Verdict:** **Already done; ignore.**

### #4 — PR (open): Extend Quick Mute across the top edge

**Upstream, part 1 — top-edge Quick Mute:** Makes double-tapping anywhere along the top edge mute, preserving corner slides.

**HotEdge today:** Mute is a configurable **corner** double-tap action (default top-right; any corner can be assigned mute). The top edge defaults to Seek with a two-finger slide, and the top-middle region has its own double-tap app launch. Extending Quick Mute across the top edge would collide with those actions and the two-finger model.

**Verdict for part 1:** **Not a fit / good to ignore.**

**Upstream, part 2 — AirPlay mute workaround:** On an AirPlay output, Core Audio accepted the mute property while the TV kept playing; the PR tracks `volumeBeforeMute` per device, detects AirPlay, sets volume to zero, and restores it on the next double-tap.

**HotEdge today:** `AudioController.refresh()`/`toggleMute()` only read/write the device mute property; there is no AirPlay detection or volume-zero/restore fallback. Also, when the native HUD is in use, `AppCoordinator.toggleMute()` posts the system `.mute` media key first; that path must be checked on AirPlay too.

**Verdict for part 2:** **Needs doing.** Port the AirPlay mute behavior into `AudioController` (or a testable helper) and make both the direct-write and native-HUD mute paths handle AirPlay outputs correctly. Hardware validation with an AirPlay target is required.

### #5 — PR (open): Fix edge tracking and Play/Pause controls

**Upstream, playback part:** Routes Play/Pause through the active macOS media session (MediaRemote private command), falls back to the media key when unavailable/rejected, avoids double-toggling, and sends matching key-down/key-up flags/payloads.

**HotEdge today:** Already done and extended:
- `SystemMusicSessionController.togglePlayPause(for:)` targets the active app's session: AppleScript for Music/Spotify, targeted MediaRemote via `MRNowPlayingRequest` for other apps.
- `AppCoordinator.toggleActivePlayPause()` invokes that controller for the active bundle and falls back to `mediaKeys.send(.playPause)` only when `handled == false` or no active app is known.
- `MediaKeyController.press` posts matching down/up events with the same flags.

**HotEdge today, edge tracking part:** Not done in `SlideEngine`: no check that an active slide remains in its assigned edge region (including `bottomQuarterOnly`/bottom-corner boundaries); moved slides only end after `lostFrames > 5` or a missing-ID gap > 0.12 s; zero-contact frames are dropped before reaching the engine; contact replacement by a reused ID after a gap is not rejected.

**Verdict:** **Partly needs doing.** Keep HotEdge's playback path as-is (it already satisfies the PR's playback goals). Take the gesture boundary/lift/contact-gap fixes via #22, #25 and #9, adapted to the two-finger model.

### #6 — Issue: Slide using 2 fingers

**Upstream:** Requests two-finger sliding to avoid accidental single-finger triggers while typing/touching edges; links PR #7.

**HotEdge today:** All edge slides and swipes already require exactly two fingers: one resting away from the edges and one on an enabled edge. One-finger touches are ignored; both fingers on edges or both away are rejected; the hold finger must stay still. Documented in `README.md` and `docs/user/gestures.md`.

**Verdict:** **Already done; ignore.**

### #7 — PR (open): Require 2 fingers for edge slides

**Upstream:** Changes single-finger sliders to require “2+ fingers” and skips a slide when both fingers are in the same column (`< 0.05` normalized). No tests/snapshots/hardware run.

**HotEdge today:** Already has a stricter, tested two-finger model with hold stillness and scroll handoff. #7 would allow 3+ finger system gestures to start slides and relies on a fragile same-column heuristic.

**Verdict:** **Already solved; bad/inferior code, do not port.**

### #8 — PR (open): Constrain an active edge slide to the configured band

**Upstream:** Adds `EdgeGeometry.isWithinSlideBand(edge:point:grace: 0.06)` for left/right edges; when the finger leaves the band, the level holds and re-anchors so returning to the band resumes smoothly. Bottom edge is unconstrained.

**HotEdge today:** No equivalent check. `EdgeGeometry.edge(at:)` is used only when beginning/qualifying a gesture; `SlideEngine.update` maps movement anywhere on the pad once `.level`/`.scrub` is active. Moving toward the centre keeps changing the level and keeps the cursor frozen.

**Verdict:** **Needs doing, but choose the semantics deliberately.** Ending the slide and releasing the pointer with a small grace margin (#22) is the better fit for using the pointer after adjusting. If drift tolerance is preferred, #8's hold/re-anchor is acceptable, but it must still end on lift/gap and must not leave the cursor frozen while the finger is back in the middle. Add engine tests for both leaving and (if applicable) re-entering.

### #9 — PR (open): Fix edge actions staying active after modifier release or finger lift

**Upstream:** Rechecks required modifier and edge region during updates; cancels on failure; ends immediately when the tracked contact is reported lifted; tracks contact identity and rejects continuation after a different contact or >120 ms gap; forwards zero-contact frames and persists the dropped-frame counter; adds regression tests. Two user comments report still hitting the stuck-slide bug on real Macs.

**HotEdge today:**
- Required modifiers were removed, so modifier-release checks are obsolete (Shift + Option is only fine control).
- Edge-region recheck is still missing → covered by #22/#8.
- Tracked-contact lift: HotEdge checks whether the sliding ID is still in `activeContacts`, but for a moved slide it waits until `lostFrames > 5` or a gap > 0.12 s; explicit non-touching contacts are not ended immediately.
- `TrackpadMonitor` drops empty callbacks, so a short lift followed by silence never reaches the drop threshold (#25).
- `SlideEngine` stores `lostFrames` in the gesture, but IDs are driver slots that can be reused; there is no gap check before accepting a matching ID as continuation.

**Verdict:** **Partly needs doing.** Port the lifecycle fixes: explicit-lift termination, gap-based stale reset before accepting a new contact (including reused IDs), empty-frame forwarding or equivalent gap handling, and edge-exit cancellation. Keep the dropped-frame tolerance for transient missing frames. Combine with #25 and #22; ignore the modifier parts.

### #10 — PR (open): Add an option to show the macOS volume and brightness HUD

**Upstream:** Adds opt-in “Use macOS HUD” (off by default), replays volume/brightness as 1/16 key presses when Accessibility is available, falls back to the custom HUD precisely, includes `SystemHUDStepper` tests; media remains on the custom HUD.

**HotEdge today:** Already native HUD by default when posting events is available:
- `AppCoordinator.usesSystemHUD` checks `systemHUDAvailability()` and a non-failed posting state.
- `SystemHUDStepper` drives 1/16 steps normally and 1/64 with fine control/Precise Sliding.
- Volume/brightness slides and corner mute use system key presses; a failed post or missing permission falls back to direct CoreAudio/DisplayServices writes plus the custom HUD.
- Media/Seek still use the custom HUD because macOS has no system HUD for them.

**Verdict:** **Already done / superseded; ignore.** No opt-in toggle is needed given the existing fallback; #24 asks for the same behavior and is also already satisfied.

### #11 — Issue: Intel Mac support (x86_64)

**Upstream:** Release app is arm64-only and fails to launch on a 2018 Intel MacBook Pro; README said macOS 13+ without stating architecture. Requests an Intel-compatible build or clear architecture documentation.

**HotEdge today:** `README.md` explicitly says “Prebuilt releases require Apple silicon. On an Intel Mac, build from source below.” `docs/developer/releasing.md` explains the arm64-only `macos-26` runner and arm64-only cask; `scripts/update-homebrew-cask.sh` declares `depends_on arch: :arm64`. The Swift source has no obvious arm64-only requirement, but prebuilt releases remain arm64-only.

**Verdict:** **Documentation issue already done; universal build is an optional / good idea.** If Intel prebuilt binaries become a goal, see #13. Not required while the limitation is clearly documented and source builds are supported.

### #12 — PR (open): Prevent palm mistouches on the edge sliders

**Upstream has four changes:**

1. **Bottom Quarter Only becomes a start zone.** A side slide must start in the lower quarter, then can travel the full edge height at normal speed. Upstream also makes it on by default for new installs.
2. **Ignore While Typing.** Edge touches starting within 0.5 s of a key press are ignored until lift (modifiers excluded).
3. **Palm Rejection.** Contacts with `size > 1.6` are ignored until lift; `--dump-touches` prints size/axis.
4. **Corner drag change.** With Bottom Quarter Only on, dragging from the old Quick Mute corner no longer starts a slide.

The PR author could not run `make test` (no Xcode), did not run snapshots or real hardware, and notes the palm cutoff is a guess and keypress timing without Input Monitoring is uncertain.

**HotEdge today:**
- `Settings.bottomQuarterOnly` defaults `false`. `EdgeGeometry.edge(at:)` rejects side edges above `y = 0.25`, and `EdgeGeometry.travelSpan(for:)` returns `0.75 * 0.25 = 0.1875` for side edges, compressing the whole 0–1 range into a quarter of the pad. `EdgeGeometryTests` explicitly assert the compressed span. This is genuinely twitchy and the start-zone change is a real improvement.
- Tap protection already exists via `KeyboardActivity` (`CGEventSource.secondsSinceLastEventType`) and `typingTapCooldown` (default 1.0 s, configurable 0–1.5 s, `Off` at 0), but it deliberately suppresses taps only; two-finger edge slides still work during cooldown. With the two-finger model, single-finger palm landings cannot start an edge slide anyway.
- `TouchContact` has no `size`/axis field; `TrackpadMonitor` reads `MTTouch` but drops `size`, `majorAxis`, `minorAxis`, and `--dump-touches` does not print them.
- Quick Mute is no longer a corner-drag edge gesture; corners are tap-only actions, so change 4 does not map to HotEdge.

**Verdict:** **Partly needs doing / risky parts.**
- **Good / worth doing:** change Bottom Quarter Only to a start-zone restriction while keeping the full-height travel span (update `EdgeGeometry`, docs, and the geometry tests). Decide separately whether the default should change; HotEdge currently defaults it off, and two-finger sliding already reduces accidental triggers.
- **Optional research:** expose contact `size`/axis in the model and `--dump-touches`, collect hardware data, then consider an opt-in tested palm guard.
- **Good to ignore:** “Ignore While Typing” for slides (conflicts with HotEdge's documented choice that two-finger edge slides work during typing cooldown and adds little over the two-finger model), the unverified `1.6` cutoff/default flip, and the old corner-drag behavior.

### #13 — PR (open): Build release apps as universal binaries

**Upstream:** Adds `--arch arm64 --arch x86_64` for release builds in `scripts/build-app.sh` (debug stays native), and `lipo -verify_arch` checks in `release.yml`. Debug/release signing verified; Rosetta diagnose run; not tested on a real Intel Mac or in the tag workflow.

**HotEdge today:** `scripts/build-app.sh` runs plain `swift build` for release; `.github/workflows/release.yml` runs on `macos-26` (arm64) and has no architecture check; `scripts/update-homebrew-cask.sh` writes `depends_on arch: :arm64`; README says prebuilt releases require Apple silicon.

**Verdict:** **Optional / good idea** — same recommendation as #11. If adopted, make it release-only, add the `lipo` verification to the release job, update the cask/README/docs, and validate on Intel or Rosetta; otherwise the current explicit arm64-only documentation is sufficient.

### #14 — PR (open): Fix the settings window clipping and crowding its tab strip

**Upstream:** Old settings window measured only the form, assumed a 515 pt content height, and used a SwiftUI tab strip that took content height on macOS 27 (causing clipping and a failing chrome test). The PR measures the whole view including the strip and adds a 20 pt margin.

**HotEdge today:** The architecture already differs:
- `SettingsTabBar` is hoisted into the window's toolbar as the principal titlebar item (`SettingsWindowController.SettingsRootView`), so it does not consume form height.
- `SettingsWindowController.measuredHeights` / `fittingHeight` / `regionFittingHeight` measure every tab, every Exp region × edge action and corner action, plus the General Music Behavior variants, at the fixed 540 pt width; `measuredHeight()` uses `max(515, min(tallest, 720))`.
- `SettingsWindowTests.testEveryFixedTabFitsWithoutClipping` checks each tab's fitting height against the window content height.

**Verdict:** **Already done / superseded; ignore.** If a macOS release still shows a visual clipping issue, adjust HotEdge's measurement/insets rather than porting #14's TabView layout.

### #15 — PR (open): Add a setting to hide the menu bar icon

**Upstream:** Adds forgiving-decoded `showMenuBarIcon` (default true), updates `NSStatusItem.isVisible` on settings change, adds a General toggle with footnote, and routes app reopen to Settings so users cannot get locked out.

**HotEdge today:** Already implemented:
- `Settings.showMenuBarIcon` defaults true and decodes forgivingly; reset restores true.
- `StatusItemController.refresh()` sets `statusItem?.isVisible = store.isDeveloperBuild || store.settings.showMenuBarIcon`, so the change applies immediately and XHotEdge always keeps a way back.
- General has the **Show Menu Bar Icon** toggle; docs explain reopening HotEdge from Finder/Spotlight.
- `AppDelegate.applicationShouldHandleReopen` calls `coordinator?.requestSettings()`.

**Verdict:** **Already done; ignore.**

### #16 — PR (open): Fix the pointer disappearing while the settings window is frontmost

**Upstream:** `CGDisplayHideCursor` keeps a per-app hide count that only takes effect when the app activates; a slide abandoned without `end()` left the count at 1, hiding the pointer when Settings came forward. The PR drops hide/show calls (warp still freezes the pointer) and routes every abandonment path through `endFreeze()`.

**HotEdge today:** `CursorFreezer` still calls `CGDisplayHideCursor` in `begin()` and `CGDisplayShowCursor` in `end()` with a `hidden` flag. However, HotEdge has since centralized abandonment: `AppCoordinator.revokeActiveGestureLocked()` resets the engine and ends the freezer, and is called on `stop()`, pause activation, and disabling gestures; `handle()` ends the freeze whenever `engine.isTrackingSlide` becomes false. The docs only claim the pointer stays still, not hidden. No obvious unbalanced path remains, but the hide calls are still pointless for a background accessory and carry the same risk on any missed cleanup or when Settings is active during a slide.

**Verdict:** **Partly fixed; safe cleanup still needs doing.** Remove `CGDisplayHideCursor` / `CGDisplayShowCursor` and the `hidden` state from `CursorFreezer`; keep the warp anchor and the existing centralized freeze-end lifecycle (optionally add a short comment explaining why the pointer is not hidden, as upstream did).

### #17 — PR (open): Stop the accessibility button from re-running startup work

**Upstream:** `requestAccessibility()` had accidentally copied the startup block: each press registered another update-check observer, scheduled another update check, and could re-show the permission prompt on top of System Settings. The PR makes the button only open System Settings.

**HotEdge today:** The updater and network update checks were removed entirely (About uses manual links). `AppCoordinator.requestAccessibility()` now only calls `promptForAccessibilityIfNeeded()` (guarded by `didPromptForAccessibility` and `requiresAccessibility`) and `AccessibilityPermission.openSystemSettings()`. No observers, timers or startup work are repeated.

**Verdict:** **Already done / obsolete; ignore.**

### #18 — Issue: Make edge swipe cooldown optional and prevent center swipes from triggering actions

**Upstream:** Wants only trackpad-edge swipes to trigger level actions (never center swipes) and wants the post-swipe cooldown configurable/disableable.

**HotEdge today:**
- Center swipes cannot trigger edge actions: `SlideEngine.processEdgeGesture` requires exactly two contacts with exactly one on an enabled edge; both-center or single-center touches never begin a slide, and direction locks reject perpendicular/pointer-like moves.
- `Settings.typingTapCooldown` is configurable 0–1.5 s in Feel → Typing Tap Protection, with 0 shown as “Off”. It suppresses only tap gestures; contacts held through typing are ineligible for taps until lift; two-finger edge slides intentionally remain available during cooldown.

**Verdict:** **Already done; ignore.**

### #19 — Issue: Build fails with Command Line Tools on macOS 27 SDK (`@State` macro plugin not found)

**Upstream:** On the macOS 27 SDK, `@State` is an attached macro backed by the `SwiftUIMacros` plugin, which ships with Xcode but not the standalone Command Line Tools. Upstream's `SettingsView` used `@State`, breaking `make app`/`make test` with CLT-only toolchains.

**HotEdge today:** No `@State` exists in `Sources/` or `Tests/`. Settings state uses `@StateObject` with dedicated `ObservableObject` classes (`RestoreAlertState`, `AppPickerState`, `TrackpadConfiguratorState`), and `SettingsView.swift` explicitly documents why (`@State` macro needs the SwiftUI plugin that only ships with full Xcode). Inspected the macOS 27.3 SDK: `StateObject` is a regular `@propertyWrapper` struct, while `State` has the macro variants. The package therefore already works with CLT, matching the setup docs.

**Verdict:** **Already done; ignore.** Keep the existing contributor note so future code does not reintroduce `@State`.

### #20 — PR (open): Build without the SwiftUI macro plugin (fixes #19)

**Upstream:** Replaces the one `@State` property with a plain `State(initialValue:)` stored value and `.wrappedValue`/`.projectedValue` access. Author confirmed `make app`/`make install` with CLT, but could not run tests under CLT because XCTest is absent there.

**HotEdge today:** Already avoids `@State` entirely in favor of `@StateObject` (see #19); the workaround is unnecessary and would be a regression in clarity compared with HotEdge's current ObservableObject state holders.

**Verdict:** **Already done / obsolete; ignore.** (#20's `make test` inability under CLT is an environment limitation, not an app issue; CI covers tests.)

### #21 — Issue: Feature request — two-finger modifier (hold one finger + slide with another)

**Upstream:** Requests an optional mode where one finger rests as a modifier and a second slides an edge; no edge action without the resting finger.

**HotEdge today:** This is the standard gesture model, mandatory for every edge slide/swipe rather than an option: one contact must be on an enabled edge, the other must be away from edges, both-on-edges is rejected, and the hold finger must stay still (movement cancels the gesture). Documented in `docs/user/gestures.md` and covered by `SlideEngineTests`.

**Verdict:** **Already done; ignore.**

### #22 — PR (open): Fix slide staying active after the finger leaves the edge

**Upstream:** In `SlideEngine.update`, a slider gesture ends as soon as the finger moves past the edge band plus `0.04` margin: emits `didEndSlide` with the last level, converts to an ignored gesture so lifting later does not end twice, and `isTrackingSlide` becomes false so the pointer is released immediately. Adds `testLeavingTheBandReleasesThePointer`.

**HotEdge today:** Not implemented. `SlideEngine.update` never checks `geometry.edge(at:)` or band bounds; `processEdgeGesture` only checks that the sliding ID exists, active count ≤ 2, and hold finger movement. So sliding inward toward the centre keeps changing volume/brightness and keeps the cursor frozen, exactly as upstream describes. Note HotEdge's default `edgeWidth` is `0.05` (not upstream's `0.18`), so pick the grace margin accordingly (e.g. `edgeWidth + 0.04` to `+ 0.06`).

**Verdict:** **Needs doing (high priority).** On leaving the band + grace, finish the slide (so the HUD/status refresh properly), set the gesture to ignored or clear it and clear `slidingID`/`holdStart`, and make sure `isTrackingSlide` goes false so `AppCoordinator` releases the cursor and does not end twice. Add tests for left/right/top/bottom edges, the grace margin, and lifting after leaving. Coordinate with #8's hold/re-anchor alternative and #25's stale-lift reset.

### #23 — Issue: Thank you for SlideSense! I built SwipePad on top of it

**Upstream:** Informational announcement of `m-alixn/SwipePad`, listing three possible contributions: (1) media keys FAST/REWIND 19/20 instead of NEXT/PREVIOUS 17/18, (2) retrying trackpad restart after deep sleep and on screen wake/unlock, (3) direction lock for accidental sideways edge swipes.

**HotEdge today:** HotEdge descended from SwipePad (see CHANGELOG lineage) and already has all of it plus more:
- `MediaKeyController.Key.fast = 19` / `.rewind = 20`; `.next` sends `.fast`, `.previous` sends `.rewind`.
- `AppCoordinator` observes `NSWorkspace.didWakeNotification`, `.screensDidWakeNotification` and `.sessionDidBecomeActiveNotification`, retries trackpad restart at 1.5/5/15 s (skipping active slides), and retries initial device discovery every 3 s.
- `SlideEngine` direction locks for level, Media and Seek, plus hold-finger movement cancellation.
- Also inherited/added: two-finger model, top-edge seek, three-finger play/pause tap, segmented/native HUD, media-key fixes and settings migration.

**Verdict:** **Already done / informational; ignore as an action item.**

### #24 — Issue: Use native macOS HUD for brightness and volume

**Upstream:** Requests Apple's native volume/brightness HUD instead of the custom panel, suggesting key-event approaches.

**HotEdge today:** Already uses the native macOS HUD by default for volume/brightness when Accessibility/post-event access is available, replays system keys via `SystemHUDStepper` (1/16 normal, 1/64 fine), uses the system mute key for mute, and falls back to direct CoreAudio/DisplayServices writes plus the custom HUD when permission is unavailable or posting fails. Media/Seek use the custom HUD because macOS has no corresponding system HUD.

**Verdict:** **Already done; ignore.** (Same conclusion as #10.)

### #25 — PR (open): Start a new slide from the current level after a lift

**Upstream:** With the level at 100%, sliding down to 50%, lifting, then touching the top and sliding again causes the level to jump back to 100% because the slide never ended: the pad reports a lift with only 1–2 “off” frames and then sends nothing, while the engine requires >5 lost frames to finish a moved slide. The PR ends a stale gesture when a new contact lands >0.12 s after `lastSeen`, and makes `AppCoordinator` re-read levels on that landing. Adds a replay regression test.

**HotEdge today — confirmed still present, with two-finger-engine nuances:**
1. **`SlideEngine.processEdgeGesture`:** For a moved gesture, the missing-finger branch only finishes when `lostFrames > 5` or `frame.timestamp - current.lastSeen > 0.12`; it increments `lostFrames` only on frames that actually arrive. One or two off-frames followed by silence leave the gesture alive.
2. **Contact slot reuse:** If the next touch uses the same contact ID (the driver reuses slots), `active.first(where: { $0.id == id })` finds it and continues the old gesture from its old `startY`/`startLevel` — the exact jump-to-old-level bug. If a different ID appears, the engine finishes the old gesture and `return`s, swallowing that frame; the following frame may start fresh, but stale state/refresh timing still matter.
3. **Zero-contact callbacks are dropped:** `TrackpadMonitor.handle` has `guard !contacts.isEmpty else { return }`, so empty frames never advance the grace period. Lift-state records with `isTouching == false` do arrive, but only 1–2 of them followed by silence still leave the gesture alive.
4. **`AppCoordinator.handle` level refresh:** It sets `levelRefreshNeeded = true` on empty active contacts, then refreshes brightness only when `!paused, !engine.isTrackingSlide, frame.activeContacts.count == 1, levelRefreshNeeded`. A stale tracked gesture prevents the refresh; with the two-finger model, a landing frame with both contacts (`count == 2`) also never satisfies the `count == 1` condition.

**Verdict:** **Needs doing (highest priority).** Fix both engine and coordinator:
- At the start of `SlideEngine.processEdgeGesture` (or `process`), if a gesture exists and `!active.isEmpty` and `frame.timestamp - gesture.lastSeen > 0.12`, finish the stale gesture (`didEndSlide`), clear `gesture`, `slidingID` and `holdStart`, then allow the same frame to begin a fresh two-finger gesture. Also end promptly when the tracked contact is explicitly non-touching (coordinate with #9), while preserving the dropped-frame tolerance for genuinely missing frames.
- In `AppCoordinator`, re-read brightness and rebuild the snapshot (which also captures the current audio level) when a new touch lands after a >0.12 s frame gap (upstream's `lastFrameTime` “landed” logic) regardless of stale `isTrackingSlide`; adapt to HotEdge's two-finger landing sequence (first finger down has `count == 1`, and/or refresh at the new slide begin).
- Add tests replaying: one/two off-frames then silence then new touch; reused contact ID; new slide starts from current level below old start; transient missing frames still tolerated for dropped-contact test; consecutive empty frames expire a stale gesture. Adapt upstream's single-finger test to the two-finger hold+slide model.
- Forwarding zero-contact frames from `TrackpadMonitor` (instead of dropping them) is worth doing alongside this, but the >0.12 s gap-on-new-contact reset is the key defense when the pad sends nothing at all.

---

## Suggested implementation order (future work, not part of this review)

1. **Gesture lifecycle bug fix:** #25 + #9 + #5/#2 edge pieces — stale gesture on new landing after gap, reused-ID guard, explicit-lift ending, gap/level refresh.
2. **Band exit + pointer release:** #22 + #8 + #9/#5 edge pieces — end slide with grace margin and release freeze; add band/leave/re-entry tests.
3. **Cursor freezer cleanup:** #16 — remove hide/show calls; verify all freeze-end paths (already centralized).
4. **AirPlay mute:** #4 part 2 — volume-zero/restore workaround for AirPlay, including native-HUD mute path.
5. **Bottom Quarter Only start zone:** #12 part 1 — full-height travel span with lower-quarter start, update tests/docs; decide default separately.
6. **Optional polish:** #1 live menu bar levels; #11/#13 universal release; #12 palm-size diagnostics and opt-in rejection after hardware tuning; recorded touch fixtures from #2.

These are recommendations only; no application code has been modified by this review.
